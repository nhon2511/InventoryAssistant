import { GoogleGenAI } from '@google/genai';
import { describe, expect, it, vi } from 'vitest';
import { reliableAiRead } from './ai-read-reliability.js';

// Exercise installed SDK transport, not only a mocked generateContent method.
// Every network request uses this injected fetch; no real Google/API credentials.
describe('installed Gemini SDK reliability contract', () => {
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
    await expect(reliableAiRead((abortSignal, timeout) => client.models.generateContent({
      model: 'synthetic-model', contents: 'synthetic text', config: { abortSignal, httpOptions: { timeout, retryOptions: { attempts: 1 } } },
    }), vi.fn(), { attemptTimeoutMs: 20, totalBudgetMs: 100, maxAttempts: 2, retryDelayMs: 1 })).rejects.toMatchObject({ info: { category: 'timeout' } });
    expect(fetch).toHaveBeenCalledTimes(2);
    expect(signals.every(signal => signal.aborted)).toBe(true);
  });
});
