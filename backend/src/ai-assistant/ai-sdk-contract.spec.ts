import { GoogleGenAI } from '@google/genai';
import { Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { describe, expect, it, vi } from 'vitest';
import type { PrismaService } from '../prisma/prisma.service.js';
import { AiAssistantService } from './ai-assistant.service.js';
import { reliableAiRead } from './ai-read-reliability.js';

// Exercise installed SDK transport, not only a mocked generateContent method.
// Every network request uses this injected fetch; no real Google/API credentials.
describe('installed Gemini SDK reliability contract', () => {
  it.each([429, 503])('honors HTTP %s Retry-After through the real service and SDK', async status => {
    vi.useFakeTimers();
    const fetch = vi.fn()
      .mockResolvedValueOnce(Response.json({ error: { code: status } }, {
        status, headers: { 'Retry-After': '2' },
      }))
      .mockResolvedValueOnce(Response.json({
        candidates: [{ content: { parts: [{
          text: '{"intent":"unknown","confidence":0.9,"entities":{}}',
        }] } }],
      }));
    vi.stubGlobal('fetch', fetch);
    vi.stubEnv('GEMINI_API_KEY', undefined);
    const log = vi.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    try {
      const service = new AiAssistantService(
        new ConfigService({ GEMINI_API_KEY: 'synthetic-key' }),
        {} as PrismaService,
      );
      const result = expect(service.parseIntent('synthetic')).resolves.toMatchObject({ intent: 'unknown' });
      await vi.advanceTimersByTimeAsync(1999);
      expect(fetch).toHaveBeenCalledOnce();
      await vi.advanceTimersByTimeAsync(1);
      await result;
      expect(fetch).toHaveBeenCalledTimes(2);
    } finally {
      log.mockRestore();
      warn.mockRestore();
      vi.unstubAllGlobals();
      vi.unstubAllEnvs();
      vi.useRealTimers();
    }
  });

  it('keeps the configured key and model on the Developer API despite ambient SDK settings', async () => {
    const fetch = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) =>
      Response.json({
        candidates: [{ content: { role: 'model', parts: [{
          text: '{"intent":"unknown","confidence":0.9,"entities":{}}',
        }] } }],
        modelVersion: 'gemini-synthetic-version',
      }));
    const log = vi.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    vi.stubGlobal('fetch', fetch);
    vi.stubEnv('GOOGLE_GENAI_USE_ENTERPRISE', 'true');
    vi.stubEnv('GOOGLE_GEMINI_BASE_URL', 'https://incorrect-endpoint.invalid');
    vi.stubEnv('GOOGLE_API_KEY', 'ambient-synthetic-key');
    vi.stubEnv('GEMINI_API_KEY', undefined);
    try {
      const config = new ConfigService({
        GEMINI_API_KEY: ' dedicated-synthetic-key ',
        GEMINI_MODEL: 'gemini-synthetic-model',
      });
      const service = new AiAssistantService(config, {} as PrismaService);
      await expect(service.parseIntent('synthetic-connectivity-prompt'))
        .resolves.toEqual({ intent: 'unknown', confidence: 0.9, entities: {} });
      expect(fetch).toHaveBeenCalledOnce();
      const [input, init] = fetch.mock.calls[0];
      const request = new Request(input, init);
      const url = new URL(request.url);
      expect(url.origin).toBe('https://generativelanguage.googleapis.com');
      expect(url.pathname).toMatch(/\/models\/gemini-synthetic-model:generateContent$/);
      expect(request.headers.get('x-goog-api-key')).toBe('dedicated-synthetic-key');
      expect(request.headers.has('x-server-timeout')).toBe(false);
      expect(await request.json()).toMatchObject({
        generationConfig: { responseMimeType: 'application/json' },
      });
      const output = JSON.stringify(log.mock.calls);
      expect(output).toContain('gemini-synthetic-version');
      for (const excluded of ['dedicated-synthetic-key', 'ambient-synthetic-key', 'synthetic-connectivity-prompt']) {
        expect(output).not.toContain(excluded);
      }
    } finally {
      log.mockRestore();
      vi.unstubAllGlobals();
      vi.unstubAllEnvs();
    }
  });

  it('attempts=1 does not introduce hidden retries below the application policy', async () => {
    const fetch = vi.fn(async () => new Response(JSON.stringify({ error: { code: 429, message: 'synthetic' } }),
      { status: 429, headers: { 'Content-Type': 'application/json' } }));
    const client = new GoogleGenAI({ apiKey: 'synthetic-test-key', httpOptions: { fetch, retryOptions: { attempts: 1 } } });
    await expect(client.models.generateContent({ model: 'synthetic-model', contents: 'synthetic text' })).rejects.toMatchObject({ status: 429 });
    expect(fetch).toHaveBeenCalledOnce();
  });
  it('application policy retries the SDK 503 exactly once and reads the real SDK result', async () => {
    const fetch = vi.fn().mockResolvedValueOnce(new Response(JSON.stringify({ error: { code: 503, message: 'synthetic' } }),
      { status: 503, headers: { 'Content-Type': 'application/json' } }))
      .mockResolvedValueOnce(new Response(JSON.stringify({ candidates: [{ content: { role: 'model', parts: [{ text: 'answer' }] } }], modelVersion: 'synthetic-model-version' }),
        { status: 200, headers: { 'Content-Type': 'application/json' } }));
    const client = new GoogleGenAI({ apiKey: 'synthetic-test-key', httpOptions: { fetch, retryOptions: { attempts: 1 } } });
    const result = await reliableAiRead((abortSignal, timeout) => client.models.generateContent({
      model: 'synthetic-model', contents: 'synthetic text', config: { abortSignal, httpOptions: { timeout, retryOptions: { attempts: 1 } } },
    }), vi.fn(), { attemptTimeoutMs: 200, totalBudgetMs: 500, maxAttempts: 2, retryDelayMs: 1 });
    expect(result.value.text).toBe('answer');
    expect(result.value.modelVersion).toBe('synthetic-model-version');
    expect(fetch).toHaveBeenCalledTimes(2);
  });
  it('passes cancellation through the installed SDK to the physical fetch', async () => {
    const signals: AbortSignal[] = [];
    const fetch = vi.fn((_url: string | URL | Request, init?: RequestInit) => new Promise<Response>((_, reject) => {
      const signal = init?.signal;
      if (!signal) return reject(new Error('Expected request cancellation signal'));
      signals.push(signal);
      signal.addEventListener('abort', () => reject(new DOMException('synthetic deadline', 'AbortError')), { once: true });
    }));
    const client = new GoogleGenAI({ apiKey: 'synthetic-test-key', httpOptions: { fetch, retryOptions: { attempts: 1 } } });
    await expect(reliableAiRead((abortSignal) => client.models.generateContent({
      model: 'synthetic-model', contents: 'synthetic text', config: { abortSignal, httpOptions: { retryOptions: { attempts: 1 } } },
    }), vi.fn(), { attemptTimeoutMs: 20, totalBudgetMs: 100, maxAttempts: 2, retryDelayMs: 1 })).rejects.toMatchObject({ info: { category: 'timeout' } });
    expect(fetch).toHaveBeenCalledTimes(2);
    expect(signals.every(signal => signal.aborted)).toBe(true);
  });
});
