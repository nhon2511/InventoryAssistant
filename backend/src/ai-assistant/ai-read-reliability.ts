export type AiFailureCategory = 'configuration' | 'model' | 'timeout' | 'rate_limit'
  | 'upstream' | 'network' | 'invalid_response' | 'unknown' | 'database';

export interface AiFailureInfo { category: AiFailureCategory; status?: number }
export const AI_READ_POLICY = Object.freeze({ attemptTimeoutMs: 4000, totalBudgetMs: 9000,
  maxAttempts: 2, retryDelayMs: 250 });
const transientUpstreamStatuses = new Set([500, 502, 503, 504]);

// The SDK's ApiError drops response headers. Keep only the status and retry
// hint for responses the application policy can retry.
export const fetchGeminiWithRetryHint: typeof fetch = async (input, init) => {
  const response = await fetch(input, init);
  const hint = response.headers.get('retry-after');
  if (hint === null || (response.status !== 429 && !transientUpstreamStatuses.has(response.status))) {
    return response;
  }
  void response.body?.cancel().catch(() => {});
  throw Object.assign(new Error('Gemini asked the client to wait'), {
    status: response.status,
    headers: new Headers({ 'retry-after': hint }),
  });
};

export function classifyAiFailure(error: unknown): AiFailureInfo {
  const value = error && typeof error === 'object' ? error as Record<string, unknown> : {};
  const status = typeof value.status === 'number' && Number.isInteger(value.status)
    && value.status >= 400 && value.status <= 599 ? value.status : undefined;
  if (status === 429) return { category: 'rate_limit', status };
  if (status === 408 || value.name === 'AbortError' || value.name === 'TimeoutError') return { category: 'timeout', status };
  if (status === 404) return { category: 'model', status };
  if (status && [400, 401, 403].includes(status)) return { category: 'configuration', status };
  if (status && status >= 500) return { category: 'upstream', status };
  if (error instanceof SyntaxError) return { category: 'invalid_response' };
  const cause = value.cause && typeof value.cause === 'object' ? value.cause as Record<string, unknown> : {};
  if (error instanceof TypeError || ['ECONNRESET','ETIMEDOUT','ECONNREFUSED','ENOTFOUND'].includes(String(cause.code)))
    return { category: 'network' };
  return { category: 'unknown', status };
}

export class AiReadFailure extends Error {
  constructor(readonly info: AiFailureInfo, readonly attempts: number) { super('AI read request failed'); }
}

export function safeModelName(value: string | undefined): string {
  const model = value?.trim() || 'gemini-3.5-flash-lite';
  if (!/^[A-Za-z0-9._/-]{1,100}$/.test(model)) throw new AiReadFailure({ category: 'configuration' }, 0);
  return model;
}

function retryAfterMs(error: unknown): number | undefined {
  // ApiError currently exposes status, not headers. Honor headers only when the
  // transport supplies them; never parse raw error bodies/messages for secrets.
  const headers = error && typeof error === 'object' && 'headers' in error ? error.headers : undefined;
  if (!headers || typeof headers !== 'object' || !('get' in headers) || typeof headers.get !== 'function') return undefined;
  const value: unknown = headers.get('retry-after');
  if (typeof value !== 'string' || !value.trim()) return undefined;
  if (/^\d+$/.test(value.trim())) return Number(value) * 1000;
  const date = /^[A-Za-z]{3}/.test(value) ? Date.parse(value) : NaN;
  return Number.isFinite(date) ? Math.max(0, date - Date.now()) : undefined;
}

/** Only for generation/reads. Never wrap an order mutation in this function. */
export async function reliableAiRead<T>(
  invoke: (signal: AbortSignal, timeoutMs: number) => Promise<T>,
  onFailure: (info: AiFailureInfo, attempt: number, durationMs: number) => void,
  policy = AI_READ_POLICY,
): Promise<{ value: T; attempts: number; durationMs: number }> {
  const started = performance.now();
  const elapsed = () => performance.now() - started;
  for (let attempt = 1; attempt <= policy.maxAttempts; attempt++) {
    const remaining = policy.totalBudgetMs - elapsed();
    if (remaining <= 0) throw new AiReadFailure({ category: 'timeout' }, attempt - 1);
    const timeoutMs = Math.min(policy.attemptTimeoutMs, remaining);
    const controller = new AbortController();
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      const timeout = new Promise<never>((_, reject) => {
        timer = setTimeout(() => {
          reject(new DOMException('AI deadline exceeded', 'TimeoutError'));
          controller.abort();
        }, timeoutMs);
      });
      const value = await Promise.race([invoke(controller.signal, timeoutMs), timeout]);
      return { value, attempts: attempt, durationMs: Math.round(elapsed()) };
    } catch (error) {
      const info = classifyAiFailure(error);
      onFailure(info, attempt, Math.round(elapsed()));
      const retryable = ['timeout','network','rate_limit'].includes(info.category)
        || (info.category === 'upstream' && transientUpstreamStatuses.has(info.status ?? 0));
      const delay = retryAfterMs(error) ?? policy.retryDelayMs;
      if (!retryable || attempt >= policy.maxAttempts ||
          delay >= policy.totalBudgetMs - elapsed()) throw new AiReadFailure(info, attempt);
      if (timer) { clearTimeout(timer); timer = undefined; }
      await new Promise(resolve => setTimeout(resolve, delay));
    } finally { if (timer) clearTimeout(timer); }
  }
  throw new AiReadFailure({ category: 'unknown' }, policy.maxAttempts);
}
