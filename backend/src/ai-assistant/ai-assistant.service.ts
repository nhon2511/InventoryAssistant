import {
  Injectable,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { randomUUID } from 'node:crypto';
import { GoogleGenAI, type GenerateContentConfig, type GenerateContentParameters } from '@google/genai';
import { AI_READ_POLICY, AiReadFailure, classifyAiFailure, fetchGeminiWithRetryHint, reliableAiRead, safeModelName,
  type AiFailureInfo } from './ai-read-reliability.js';
import { PrismaService } from '../prisma/prisma.service.js';
import type { ParseIntentResponseDto } from './dto/parse-intent.dto.js';
import type {
  QueryStockResponseDto,
  QueryStockRequestDto,
} from './dto/query-stock.dto.js';
import type {
  AiCreateDraftRequestDto,
  AiCreateDraftResponseDto,
} from './dto/create-draft.dto.js';

const PARSE_INTENT_SYSTEM_PROMPT = `Bạn là hệ thống NLU (Natural Language Understanding) cho ứng dụng quản lý kho hàng thông minh Smart WMS.
Nhiệm vụ: Phân tích câu tiếng Việt từ nhân viên kho và trả về JSON với đúng 3 trường sau:

{
  "intent": "<một trong các giá trị: query_stock | create_order | report | unknown>",
  "confidence": <số thực từ 0.0 đến 1.0>,
  "entities": {
    "product_name": "<tên sản phẩm nếu có, hoặc bỏ qua trường này>",
    "sku": "<mã SKU nếu có, hoặc bỏ qua>",
    "location": "<mã vị trí kệ nếu có, hoặc bỏ qua>",
    "quantity": "<số lượng dạng chuỗi nếu có, hoặc bỏ qua>",
    "unit": "<đơn vị tính nếu có, hoặc bỏ qua>",
    "type": "<INBOUND hoặc OUTBOUND nếu có, hoặc bỏ qua>",
    "lot_number": "<số LOT được nêu rõ, hoặc bỏ qua>",
    "expiry_date": "<HSD được nêu rõ, ở dạng YYYY-MM-DD, hoặc bỏ qua>"
  }
}

Quy tắc phân loại intent:
- "query_stock": hỏi về số lượng tồn kho, vị trí hàng, kiểm tra còn hàng không
- "create_order": tạo phiếu nhập kho (INBOUND) hoặc xuất kho (OUTBOUND), lấy hàng, nhập hàng
- "report": xem báo cáo, thống kê, lịch sử
- "unknown": không thuộc các loại trên
Không suy đoán số lượng, loại phiếu, LOT hoặc HSD khi người dùng chưa cung cấp.

Chỉ trả về JSON thuần túy, không có markdown, không có giải thích thêm.`;

@Injectable()
export class AiAssistantService {
  private readonly logger = new Logger(AiAssistantService.name);
  private client?: GoogleGenAI;
  private get genai(): GoogleGenAI {
    const apiKey = this.config.get<string>('GEMINI_API_KEY')?.trim();
    if (!apiKey) throw new AiReadFailure({ category: 'configuration' }, 0);
    if (!this.client) {
      // This service uses AI Studio keys for the Gemini Developer API.
      // Keep ambient Google SDK settings from redirecting these requests.
      this.client = new GoogleGenAI({ apiKey, enterprise: false, httpOptions: {
        baseUrl: 'https://generativelanguage.googleapis.com',
        fetch: fetchGeminiWithRetryHint,
        retryOptions: { attempts: 1 },
      } });
      // Server-only metadata; never keys, prompts, user IDs or raw provider errors.
      this.logger.log(JSON.stringify({ event: 'ai_runtime', model: this.model, configured: true,
        ...AI_READ_POLICY, sdkAttempts: 1 }));
    }
    return this.client;
  }
  private get model(): string {
    return safeModelName(this.config.get<string>('GEMINI_MODEL'));
  }

  constructor(
    private readonly config: ConfigService,
    private readonly prisma: PrismaService,
  ) {
    // Server-only operational metadata. Never log credentials or fail core boot
    // merely because an optional AI model is misconfigured.
    let model = 'invalid';
    try { model = this.model; } catch { /* reported safely on the next AI call */ }
    this.logger.log(JSON.stringify({ event: 'ai_runtime_configuration', model,
      configured: !!this.config.get<string>('GEMINI_API_KEY')?.trim(),
      attemptTimeoutMs: AI_READ_POLICY.attemptTimeoutMs,
      totalGenerationBudgetMs: AI_READ_POLICY.totalBudgetMs,
      maxAttempts: AI_READ_POLICY.maxAttempts }));
  }

  private unavailable(info: AiFailureInfo): ServiceUnavailableException {
    const message = info.category === 'rate_limit'
      ? 'AI đang quá tải. Vui lòng thử lại sau ít giây.'
      : info.category === 'timeout' ? 'AI phản hồi quá chậm. Vui lòng thử lại.'
      : ['configuration', 'model'].includes(info.category)
        ? 'AI chưa sẵn sàng. Vui lòng liên hệ quản trị viên.'
        : info.category === 'database' ? 'Không thể đọc dữ liệu tồn kho lúc này. Vui lòng thử lại.'
          : 'AI tạm thời không khả dụng. Vui lòng thử lại.';
    return new ServiceUnavailableException(message);
  }

  private readContext(operation: 'parse_intent' | 'query_stock') {
    const context = { requestId: randomUUID(), startedAt: Date.now() };
    let model = 'invalid';
    try { model = this.model; } catch { /* safe metadata, validation occurs in generate */ }
    this.logger.log(JSON.stringify({ event: 'ai_read_start', requestId: context.requestId, operation, model }));
    return context;
  }

  private async generate(operation: 'parse_intent' | 'query_stock',
    contents: GenerateContentParameters['contents'], config: GenerateContentConfig,
    context: { requestId: string; startedAt: number }) {
    const { requestId } = context;
    try {
      const genai = this.genai;
      const model = this.model;
      const result = await reliableAiRead(
        // The SDK's timeout also sets X-Server-Timeout. Gemini rejects the
        // short local budget as a server deadline, so cancel via the signal.
        (abortSignal) => genai.models.generateContent({ model, contents,
          config: { ...config, abortSignal, httpOptions: { retryOptions: { attempts: 1 } } } }),
        (info, attempt, durationMs) => this.logger.warn(JSON.stringify({ event: 'ai_read_failure',
          requestId, operation, model, stage: 'provider', ...info, attempt, durationMs })),
      );
      return { ...result, model };
    } catch (error) {
      const info = error instanceof AiReadFailure ? error.info : classifyAiFailure(error);
      if (!(error instanceof AiReadFailure) || error.attempts === 0)
        this.logger.warn(JSON.stringify({ event: 'ai_read_failure', requestId, operation, stage: 'configuration',
          ...info, attempt: 0, durationMs: Date.now() - context.startedAt }));
      throw this.unavailable(info);
    }
  }

  private logReadSuccess(
    operation: 'parse_intent' | 'query_stock',
    requestId: string,
    result: { model: string; value: { modelVersion?: string }; attempts: number; durationMs: number },
  ) {
    const { model, attempts, durationMs, value: { modelVersion } } = result;
    this.logger.log(JSON.stringify({ event: 'ai_read_success', requestId, operation, model,
      modelVersion: modelVersion && /^[A-Za-z0-9._/-]{1,100}$/.test(modelVersion) ? modelVersion : undefined,
      attempts, durationMs }));
  }

  // ─── 1. Parse Intent ──────────────────────────────────────────────────────

  async parseIntent(text: string): Promise<ParseIntentResponseDto> {
    const context = this.readContext('parse_intent');
    try {
      const response = await this.generate('parse_intent',
        [{ role: 'user', parts: [{ text }] }], {
          systemInstruction: PARSE_INTENT_SYSTEM_PROMPT,
          responseMimeType: 'application/json',
          temperature: 0.1,
        }, context);

      const raw = response.value.text ?? '';
      const parsed = JSON.parse(raw) as {
        intent?: string;
        confidence?: number;
        entities?: Record<string, string>;
      };

      if (!parsed || !['query_stock', 'create_order', 'report', 'unknown'].includes(parsed.intent ?? '')
          || typeof parsed.confidence !== 'number' || !Number.isFinite(parsed.confidence)
          || parsed.confidence < 0 || parsed.confidence > 1 || !parsed.entities
          || Array.isArray(parsed.entities) || typeof parsed.entities !== 'object'
          || Object.values(parsed.entities).some(value => typeof value !== 'string')) {
        throw new SyntaxError('Invalid AI intent response');
      }

      this.logReadSuccess('parse_intent', context.requestId, response);
      return {
        intent: parsed.intent!,
        confidence: parsed.confidence,
        entities: parsed.entities,
      };
    } catch (error) {
      if (error instanceof ServiceUnavailableException) throw error;
      const info = classifyAiFailure(error);
      this.logger.warn(JSON.stringify({ event: 'ai_read_failure', requestId: context.requestId,
        operation: 'parse_intent', stage: 'response_validation', ...info, durationMs: Date.now() - context.startedAt }));
      throw this.unavailable(info);
    }
  }

  // ─── 2. Query Stock ───────────────────────────────────────────────────────

  async queryStock(
    query: QueryStockRequestDto,
  ): Promise<QueryStockResponseDto> {
    const context = this.readContext('query_stock');
    let stage: 'database' | 'provider' = 'database';
    try {
      // Truy vấn DB thực tế: fuzzy search theo tên sản phẩm / SKU / vị trí
      const items = await this.prisma.$queryRaw<
        Array<{
          productName: string;
          sku: string;
          location: string;
          quantity: bigint;
          unit: string;
        }>
      >`
        SELECT
          p.name        AS "productName",
          p.sku         AS sku,
          l.location_barcode AS location,
          COALESCE(ii.quantity_on_hand - ii.quantity_reserved, 0) AS quantity,
          COALESCE(p.unit, 'cái')  AS unit
        FROM public.products p
        LEFT JOIN public.inventory_items ii ON ii.product_id = p.id
        LEFT JOIN public.locations l ON l.id = ii.location_id
        WHERE
          (
            ${query.product_name ? query.product_name : null}::text IS NULL
            OR p.name ILIKE ${'%' + (query.product_name ?? '') + '%'}
            OR p.sku  ILIKE ${'%' + (query.product_name ?? '') + '%'}
          )
          AND (
            ${query.sku ? query.sku : null}::text IS NULL
            OR p.sku ILIKE ${'%' + (query.sku ?? '') + '%'}
          )
          AND (
            ${query.location ? query.location : null}::text IS NULL
            OR l.location_barcode ILIKE ${'%' + (query.location ?? '') + '%'}
            OR l.zone_code ILIKE ${'%' + (query.location ?? '') + '%'}
          )
        ORDER BY p.name, l.location_barcode
        LIMIT 20
      `;

      const mapped = items.map((r) => ({
        productName: r.productName,
        sku: r.sku,
        location: r.location ?? '—',
        quantity: Number(r.quantity),
        unit: r.unit,
      }));

      // Sinh câu trả lời tự nhiên qua Gemini
      const dataContext =
        mapped.length > 0
          ? mapped
              .map(
                (i) =>
                  `${i.productName} (SKU: ${i.sku}) tại kệ ${i.location}: ${i.quantity} ${i.unit}`,
              )
              .join('\n')
          : 'Không tìm thấy sản phẩm nào phù hợp.';

      const answerPrompt = `Dựa trên dữ liệu tồn kho thực tế dưới đây, hãy trả lời ngắn gọn, tự nhiên bằng tiếng Việt cho nhân viên kho:

Dữ liệu:
${dataContext}

Câu hỏi ban đầu: tra cứu tồn kho${query.product_name ? ` "${query.product_name}"` : ''}${query.location ? ` tại kệ "${query.location}"` : ''}.

Chỉ trả về câu trả lời dạng văn bản thuần, không có markdown.`;

      stage = 'provider';
      const answerResp = await this.generate('query_stock',
        [{ role: 'user', parts: [{ text: answerPrompt }] }], { temperature: 0.3 }, context);
      const answer = answerResp.value.text?.trim();
      if (answer) {
        this.logReadSuccess('query_stock', context.requestId, answerResp);
      } else {
        this.logger.warn(JSON.stringify({ event: 'ai_read_failure', requestId: context.requestId,
          operation: 'query_stock', stage: 'response_validation', category: 'invalid_response',
          durationMs: answerResp.durationMs, fallback: 'stock_rows' }));
      }

      return {
        answer: answer || dataContext,
        items: mapped,
      };
    } catch (error) {
      if (error instanceof ServiceUnavailableException) throw error;
      const info: AiFailureInfo = stage === 'database' ? { category: 'database' } : classifyAiFailure(error);
      this.logger.warn(JSON.stringify({ event: 'ai_read_failure', requestId: context.requestId,
        operation: 'query_stock', stage, ...info, ...(stage === 'database' ? { attempt: 0 } : {}),
        durationMs: Date.now() - context.startedAt }));
      throw this.unavailable(info);
    }
  }

  // ─── 3. Create Draft Order ────────────────────────────────────────────────

  async createDraftOrder(
    dto: AiCreateDraftRequestDto,
    actorId: string | null,
  ): Promise<AiCreateDraftResponseDto> {
    const missingFields: string[] = [];

    const productName = dto.product_name?.trim();
    const quantity = dto.quantity?.trim() ?? '';
    const qty = Number(quantity);
    if (!productName) missingFields.push('product_name');
    if (!/^\d+$/.test(quantity) || !Number.isInteger(qty) || qty <= 0 || qty > 2147483647) {
      missingFields.push('quantity');
    }

    if (missingFields.length > 0) {
      return {
        message: `Để tạo phiếu ${dto.type === 'INBOUND' ? 'nhập' : 'xuất'} kho, bạn cần cung cấp thêm: ${missingFields.join(', ')}.`,
        requiresConfirmation: false,
        missingFields,
      };
    }

    try {
      // Tìm product theo tên (fuzzy)
      const products = await this.prisma.product.findMany({
        where: { name: { contains: productName, mode: 'insensitive' } },
        take: 1,
        select: { id: true, name: true, sku: true, unit: true },
      });

      if (products.length === 0) {
        return {
          message: `Không tìm thấy sản phẩm "${dto.product_name}" trong hệ thống.`,
          requiresConfirmation: false,
          missingFields: ['product_name'],
        };
      }
      const product = products[0];

      // Tìm location nếu có
      let locationId: string | undefined;
      if (dto.location) {
        const loc = await this.prisma.location.findFirst({
          where: {
            OR: [
              {
                locationBarcode: {
                  contains: dto.location,
                  mode: 'insensitive',
                },
              },
              { zoneCode: { contains: dto.location, mode: 'insensitive' } },
            ],
          },
          select: { id: true, locationBarcode: true },
        });
        if (loc) locationId = loc.id;
      }

      // Tạo phiếu nháp qua Prisma
      const now = new Date();
      const prefix = `${dto.type === 'INBOUND' ? 'AI-INB' : 'AI-OUTB'}-${now.getFullYear()}${String(now.getMonth() + 1).padStart(2, '0')}`;
      const lastOrder = await this.prisma.warehouseOrder.findFirst({
        where: { orderCode: { startsWith: prefix } },
        orderBy: { orderCode: 'desc' },
        select: { orderCode: true },
      });
      let nextSeq = 1;
      if (lastOrder) {
        const parts = lastOrder.orderCode.split('-');
        const last = parseInt(parts[parts.length - 1], 10);
        if (!isNaN(last)) nextSeq = last + 1;
      }
      const orderCode = `${prefix}-${String(nextSeq).padStart(4, '0')}`;

      const draft = await this.prisma.warehouseOrder.create({
        data: {
          orderCode,
          type: dto.type,
          // AI requests enter the same reviewable state as manually saved drafts.
          status: 'PENDING',
          createdBy: actorId,
          note: dto.note ?? `Tạo tự động bởi AI Assistant`,
          items: {
            create: [
              {
                productId: product.id,
                locationId: locationId ?? null,
                expectedQuantity: qty,
                actualQuantity: 0,
              },
            ],
          },
        },
        include: {
          items: {
            include: {
              product: {
                select: { id: true, name: true, sku: true, unit: true },
              },
              location: { select: { id: true, locationBarcode: true } },
            },
          },
        },
      });

      return {
        message: `Đã tạo phiếu nháp ${draft.orderCode} thành công. Vui lòng kiểm tra và xác nhận.`,
        draft: draft as unknown as Record<string, unknown>,
        requiresConfirmation: true,
      };
    } catch {
      // A mutation has no automatic retry; raw Prisma errors may contain SQL/credentials.
      this.logger.error(JSON.stringify({ event: 'ai_draft_failure', operation: 'create_draft', category: 'database', attempts: 1 }));
      return {
        message: 'Có lỗi xảy ra khi tạo phiếu nháp. Vui lòng thử lại.',
        requiresConfirmation: false,
      };
    }
  }
}
