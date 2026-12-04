import { afterEach, describe, expect, it, vi } from 'vitest';
import { AiReadFailure, classifyAiFailure, reliableAiRead, safeModelName } from './ai-read-reliability.js';

afterEach(() => vi.useRealTimers());
describe('bounded read-only AI generation', () => {
  it.each([429,500,502,503,504])('retries transient HTTP %s once then returns success', async status => {
    vi.useFakeTimers();
    const call = vi.fn().mockRejectedValueOnce({ status, message: 'private body' }).mockResolvedValueOnce('answer');
    const diagnostics = vi.fn();
    const result = reliableAiRead(call, diagnostics);
    await vi.runAllTimersAsync();
    expect((await result).value).toBe('answer');
    expect(call).toHaveBeenCalledTimes(2);
    expect(JSON.stringify(diagnostics.mock.calls)).not.toContain('private');
  });
  it.each([400,401,403,404,501])('does not retry permanent HTTP %s', async status => {
    const call = vi.fn().mockRejectedValue({ status });
    await expect(reliableAiRead(call, vi.fn())).rejects.toBeInstanceOf(AiReadFailure);
    expect(call).toHaveBeenCalledOnce();
  });
  it('stops persistent upstream failures after exactly two attempts', async () => {
    vi.useFakeTimers();
    const call=vi.fn().mockRejectedValue({ status:503 });
    const result=reliableAiRead(call,vi.fn());
    const rejection=expect(result).rejects.toMatchObject({ info:{category:'upstream',status:503},attempts:2 });
    await vi.runAllTimersAsync(); await rejection;
    expect(call).toHaveBeenCalledTimes(2);
  });
  it('aborts non-settling attempts and stays inside the overall generation budget', async () => {
    vi.useFakeTimers(); const signals:AbortSignal[]=[];
    const call=vi.fn((signal:AbortSignal)=>{ signals.push(signal); return new Promise(()=>undefined); });
    const start=Date.now(); const result=reliableAiRead(call,vi.fn());
    const rejection=expect(result).rejects.toMatchObject({ info:{category:'timeout'}, attempts:2 });
    await vi.runAllTimersAsync(); await rejection;
    expect(Date.now()-start).toBeLessThanOrEqual(9000);
    expect(signals).toHaveLength(2); expect(signals.every(s=>s.aborted)).toBe(true);
  });
  it('reports timeout even if the transport resolves during abort', async () => {
    vi.useFakeTimers();
    const call = vi.fn((signal: AbortSignal) => new Promise(resolve => {
      signal.addEventListener('abort', () => resolve('late response'), { once: true });
    }));
    const failure = expect(reliableAiRead(call, vi.fn())).rejects.toMatchObject({
      info: { category: 'timeout' }, attempts: 2,
    });
    await vi.runAllTimersAsync();
    await failure;
  });
  it('uses the remaining total budget after backoff despite a wall clock jump', async () => {
    vi.useFakeTimers();
    const call = vi.fn((_: AbortSignal, _timeoutMs: number) => new Promise(() => {}));
    const failure = expect(reliableAiRead(call, vi.fn(), {
      totalBudgetMs: 4500, attemptTimeoutMs: 4000, retryDelayMs: 250, maxAttempts: 2,
    })).rejects.toMatchObject({ info: { category: 'timeout' }, attempts: 2 });
    await vi.advanceTimersByTimeAsync(4000);
    vi.setSystemTime(Date.now() - 60_000);
    await vi.advanceTimersByTimeAsync(250);
    expect(call.mock.calls.map(([, timeout]) => timeout)).toEqual([4000, 250]);
    await vi.advanceTimersByTimeAsync(250);
    await failure;
  });
  it('honors Retry-After without retrying before the specified delay', async () => {
    vi.useFakeTimers();
    const call=vi.fn().mockRejectedValueOnce({ status:429,headers:new Headers({'retry-after':'2'}) }).mockResolvedValue('answer');
    const result=reliableAiRead(call,vi.fn());
    await vi.advanceTimersByTimeAsync(1999); expect(call).toHaveBeenCalledOnce();
    await vi.advanceTimersByTimeAsync(1); expect((await result).attempts).toBe(2);
  });
  it('does not sleep beyond budget for a long Retry-After', async () => {
    const call=vi.fn().mockRejectedValue({ status:429,headers:new Headers({'retry-after':'60'}) });
    await expect(reliableAiRead(call,vi.fn())).rejects.toMatchObject({ info:{category:'rate_limit'},attempts:1 });
    expect(call).toHaveBeenCalledOnce();
  });
  it('uses default backoff for a malformed Retry-After value', async () => {
    vi.useFakeTimers();
    const call = vi.fn()
      .mockRejectedValueOnce({ status: 429, headers: new Headers({ 'retry-after': '-5' }) })
      .mockResolvedValueOnce('answer');
    const result = reliableAiRead(call, vi.fn());
    await vi.advanceTimersByTimeAsync(249);
    expect(call).toHaveBeenCalledOnce();
    await vi.advanceTimersByTimeAsync(1);
    expect((await result).attempts).toBe(2);
  });
  it('retries transport errors while unknown errors are not guessed as retryable', async () => {
    vi.useFakeTimers();
    const call=vi.fn().mockRejectedValueOnce(new TypeError('private fetch URL')).mockResolvedValue('answer');
    const result=reliableAiRead(call,vi.fn()); await vi.runAllTimersAsync(); await result;
    expect(call).toHaveBeenCalledTimes(2);
    expect(classifyAiFailure(new Error('private text mentioning 429'))).toEqual({category:'unknown',status:undefined});
  });
  it('validates model names before writing them to server metadata', () => {
    expect(safeModelName(undefined)).toBe('gemini-3.5-flash-lite');
    expect(safeModelName(' configured-model ')).toBe('configured-model');
    expect(()=>safeModelName('private\nkey=value')).toThrow(AiReadFailure);
  });
});
