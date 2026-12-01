import { ConfigService } from '@nestjs/config';
import { ServiceUnavailableException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';
import { AiAssistantService } from './ai-assistant.service.js';

const mocks = vi.hoisted(() => ({ generateContent: vi.fn() }));
vi.mock('@google/genai', () => ({
  GoogleGenAI: class {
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
        message: 'AI temporarily unavailable.',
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
});
