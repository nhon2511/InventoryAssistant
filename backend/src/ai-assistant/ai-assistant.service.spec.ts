import { ConfigService } from '@nestjs/config';
import { Logger, ServiceUnavailableException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';
import { AiAssistantService } from './ai-assistant.service.js';

const mocks = vi.hoisted(() => ({ generateContent: vi.fn(), options: vi.fn() }));
vi.mock('@google/genai', () => ({
  GoogleGenAI: class {
    constructor(options: unknown) { mocks.options(options); }
    models = { generateContent: mocks.generateContent };
  },
}));
function service(values: Record<string, string | undefined>, query = vi.fn()) {
  return new AiAssistantService(
    { get: (key: string) => values[key] } as ConfigService,
    { $queryRaw: query } as unknown as PrismaService,
  );
}
describe('AI runtime configuration', () => {
  beforeEach(() => {
    mocks.generateContent.mockReset();
    mocks.options.mockReset();
  });
  it('reports resolved runtime model and policy without logging credentials', () => {
    const log = vi.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    try {
      service({ GEMINI_MODEL: 'gemini-3.5-flash-lite', GEMINI_API_KEY: 'private-test-credential' });
      const output = JSON.stringify(log.mock.calls);
      expect(output).toContain('ai_runtime_configuration');
      expect(output).toContain('gemini-3.5-flash-lite');
      expect(output).not.toContain('private-test-credential');
    } finally { log.mockRestore(); }
  });
  it('starts without AI credentials but rejects AI calls with 503', async () => {
    await expect(service({}).parseIntent('demo')).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
    expect(mocks.generateContent).not.toHaveBeenCalled();
  });
  it('uses configured model and parses the actual provider response', async () => {
    mocks.generateContent.mockResolvedValue({
      text: '{"intent":"query_stock","confidence":0.9,"entities":{}}',
    });
    const result = await service({
      GEMINI_API_KEY: 'synthetic-test-key',
      GEMINI_MODEL: 'configured-model',
    }).parseIntent('demo');
    expect(result.intent).toBe('query_stock');
    expect(mocks.generateContent).toHaveBeenCalledWith(
      expect.objectContaining({ model: 'configured-model' }),
    );
  });
  it('does not disguise a provider error as successful unknown intent', async () => {
    mocks.generateContent.mockRejectedValue(
      new Error('private provider details'),
    );
    let failure: unknown;
    try {
      await service({ GEMINI_API_KEY: 'synthetic-test-key' }).parseIntent(
        'demo',
      );
    } catch (error) {
      failure = error;
    }
    expect(failure).toBeInstanceOf(ServiceUnavailableException);
    expect((failure as ServiceUnavailableException).getResponse()).toEqual(
      expect.objectContaining({
        message: 'AI tạm thời không khả dụng. Vui lòng thử lại.',
        statusCode: 503,
      }),
    );
  });
  it('queries the existing public schema and available stock', async () => {
    const query = vi.fn().mockResolvedValue([
      {
        productName: 'Demo',
        sku: 'DEMO',
        location: 'DEMO',
        quantity: 3,
        unit: 'Pcs',
      },
    ]);
    mocks.generateContent.mockResolvedValue({ text: 'Demo answer' });
    const result = await service(
      { GEMINI_API_KEY: 'synthetic-test-key' },
      query,
    ).queryStock({ sku: 'DEMO' });
    expect(query.mock.calls[0][0].join('')).toContain('FROM public.products');
    expect(query.mock.calls[0][0].join('')).toContain(
      'ii.quantity_on_hand - ii.quantity_reserved',
    );
    expect(result.items[0].quantity).toBe(3);
  });
  it('uses one SDK attempt and local cancellation without a provider timeout', async () => {
    mocks.generateContent.mockResolvedValue({ text: '{"intent":"unknown","confidence":0.2,"entities":{}}' });
    await service({ GEMINI_API_KEY: 'synthetic-test-key' }).parseIntent('demo');
    expect(mocks.options).toHaveBeenCalledWith(expect.objectContaining({ httpOptions: expect.objectContaining({
      retryOptions: { attempts: 1 },
    }) }));
    expect(mocks.options.mock.calls[0][0].httpOptions).not.toHaveProperty('timeout');
    expect(mocks.generateContent).toHaveBeenCalledWith(expect.objectContaining({ config: expect.objectContaining({
      abortSignal: expect.any(AbortSignal), httpOptions: { retryOptions: { attempts: 1 } },
    }) }));
  });
  it('does not retry invalid provider JSON or turn it into a successful unknown', async () => {
    mocks.generateContent.mockResolvedValue({ text: 'private malformed provider body' });
    await expect(service({ GEMINI_API_KEY: 'synthetic-test-key' }).parseIntent('demo')).rejects.toBeInstanceOf(ServiceUnavailableException);
    expect(mocks.generateContent).toHaveBeenCalledOnce();
  });
  it('rejects structurally invalid intent instead of accepting a provider hallucination', async () => {
    mocks.generateContent.mockResolvedValue({ text: '{"intent":"create_order","confidence":3,"entities":{"quantity":-1}}' });
    await expect(service({ GEMINI_API_KEY: 'synthetic-test-key' }).parseIntent('demo')).rejects.toBeInstanceOf(ServiceUnavailableException);
    expect(mocks.generateContent).toHaveBeenCalledOnce();
  });
  it('classifies a database query failure separately and does not invoke Gemini', async () => {
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    try {
      const query = vi.fn().mockRejectedValue(new Error('private database connection and credentials'));
      await expect(service({ GEMINI_API_KEY: 'synthetic-test-key' }, query).queryStock({})).rejects.toThrow('Không thể đọc dữ liệu tồn kho');
      expect(query).toHaveBeenCalledOnce();
      expect(mocks.generateContent).not.toHaveBeenCalled();
      expect(warn).toHaveBeenCalledWith(expect.stringContaining('"category":"database"'));
      expect(JSON.stringify(warn.mock.calls)).not.toContain('private');
    } finally { warn.mockRestore(); }
  });
  it('correlates the database failure with operation start and zero provider attempts', async () => {
    const log = vi.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    try {
      const query = vi.fn().mockRejectedValue(new Error('private warehouse and connection detail'));
      await expect(service({ GEMINI_API_KEY: 'private-key', GEMINI_MODEL: 'configured-model' },query)
        .queryStock({ product_name: 'private warehouse data' })).rejects.toBeInstanceOf(ServiceUnavailableException);
      const start=log.mock.calls.map(c=>JSON.parse(String(c[0]))).find(e=>e.event==='ai_read_start');
      const failure=JSON.parse(String(warn.mock.calls[0][0]));
      expect(failure).toMatchObject({ requestId:start.requestId, operation:'query_stock', stage:'database', category:'database',attempt:0,durationMs:expect.any(Number) });
      expect(start.model).toBe('configured-model');
      expect(mocks.generateContent).not.toHaveBeenCalled();
      expect(JSON.stringify([...log.mock.calls,...warn.mock.calls])).not.toContain('private');
    } finally { log.mockRestore();warn.mockRestore(); }
  });
  it.each([
    ['malformed JSON', 'private invalid response'],
    ['empty text', ''],
    ['missing text', undefined],
    ['missing entities', '{"intent":"query_stock","confidence":0.9}'],
  ])('correlates %s with the request start without logging success', async (_, text) => {
    const log = vi.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    try {
      mocks.generateContent.mockResolvedValueOnce({text});
      await expect(service({GEMINI_API_KEY:'private-key'}).parseIntent('private prompt')).rejects.toBeInstanceOf(ServiceUnavailableException);
      const events = log.mock.calls.map(c => JSON.parse(String(c[0])));
      const start = events.find(e => e.event === 'ai_read_start');
      expect(start.requestId).toEqual(expect.any(String));
      expect(events.some(e => e.event === 'ai_read_success')).toBe(false);
      expect(JSON.parse(String(warn.mock.calls[0][0]))).toMatchObject({requestId:start.requestId,stage:'response_validation',category:'invalid_response',durationMs:expect.any(Number)});
      expect(mocks.generateContent).toHaveBeenCalledOnce();
      expect(JSON.stringify([...log.mock.calls,...warn.mock.calls])).not.toContain('private');
    } finally { log.mockRestore();warn.mockRestore(); }
  });
  it('returns the stock fallback for blank Gemini output and logs a correlated validation failure', async () => {
    const log = vi.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    try {
      mocks.generateContent.mockResolvedValueOnce({ text: '   ' });
      const query = vi.fn().mockResolvedValue([
        { productName: 'private fixture', sku: 'fixture-sku', location: 'fixture-bin', quantity: 7n, unit: 'cái' },
      ]);
      const response = await service({ GEMINI_API_KEY: 'private-key' }, query).queryStock({});
      expect(response.answer).toContain('7 cái');
      expect(response.items[0].quantity).toBe(7);
      const events = log.mock.calls.map(c => JSON.parse(String(c[0])));
      const start = events.find(e => e.event === 'ai_read_start');
      expect(events.some(e => e.event === 'ai_read_success')).toBe(false);
      expect(JSON.parse(String(warn.mock.calls[0][0]))).toMatchObject({
        requestId: start.requestId, category: 'invalid_response', fallback: 'stock_rows',
      });
      expect(mocks.generateContent).toHaveBeenCalledOnce();
      expect(JSON.stringify([...log.mock.calls, ...warn.mock.calls])).not.toContain('private');
    } finally { log.mockRestore(); warn.mockRestore(); }
  });
  it('logs model version and operation correlation without prompts, credentials or error bodies', async () => {
    const log = vi.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    try {
      mocks.generateContent.mockResolvedValueOnce({ text: '{"intent":"unknown","confidence":0.2,"entities":{}}', modelVersion: 'gemini-test-version' });
      const instance = service({ GEMINI_API_KEY: 'private-test-key', GEMINI_MODEL: 'configured-model' });
      await instance.parseIntent('private prompt');
      expect(JSON.stringify(log.mock.calls)).toContain('gemini-test-version');
      mocks.generateContent.mockRejectedValueOnce({ status: 404, message: 'private provider key and body' });
      await expect(instance.parseIntent('private prompt')).rejects.toThrow('AI chưa sẵn sàng');
      expect(warn).toHaveBeenCalledWith(expect.stringContaining('"category":"model"'));
      expect(JSON.stringify([...log.mock.calls,...warn.mock.calls])).not.toContain('private');
    } finally { log.mockRestore(); warn.mockRestore(); }
  });
  it('does not retry draft database mutations or log their raw exception', async () => {
    const errorLog = vi.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
    const create = vi.fn().mockRejectedValue(new Error('private database detail'));
    const prisma = { product: { findMany: vi.fn().mockResolvedValue([{ id: 'demo', name: 'Demo' }]) },
      warehouseOrder: { findFirst: vi.fn().mockResolvedValue(null), create } };
    try {
      const instance = new AiAssistantService({ get: () => undefined } as unknown as ConfigService, prisma as unknown as PrismaService);
      const result = await instance.createDraftOrder({ product_name: 'Demo', quantity: '2', type: 'INBOUND' }, 'synthetic-actor');
      expect(result.requiresConfirmation).toBe(false);
      expect(create).toHaveBeenCalledOnce();
      expect(create).toHaveBeenCalledWith(expect.objectContaining({
        data: expect.objectContaining({ status: 'PENDING' }),
      }));
      expect(mocks.generateContent).not.toHaveBeenCalled();
      expect(JSON.stringify(errorLog.mock.calls)).not.toContain('private');
    } finally { errorLog.mockRestore(); }
  });
  it('rejects draft requests with location only or malformed quantities before any DB read', async () => {
    const findMany = vi.fn();
    const instance = new AiAssistantService(
      new ConfigService(),
      { product: { findMany } } as unknown as PrismaService,
    );
    await expect(instance.createDraftOrder({
      location: 'BIN-1', quantity: '2', type: 'INBOUND',
    }, 'synthetic-actor')).resolves.toMatchObject({
      requiresConfirmation: false, missingFields: ['product_name'],
    });
    await expect(instance.createDraftOrder({
      product_name: 'Demo', quantity: '2.5', type: 'OUTBOUND',
    }, 'synthetic-actor')).resolves.toMatchObject({
      requiresConfirmation: false, missingFields: ['quantity'],
    });
    expect(findMany).not.toHaveBeenCalled();
  });
});
