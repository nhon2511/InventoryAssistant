import { corsOptions } from './cors.js';

describe('CORS configuration', () => {
  it('allows each configured origin separately', () => {
    expect(corsOptions('http://localhost:8080, http://127.0.0.1:8080')).toEqual({
      origin: ['http://localhost:8080', 'http://127.0.0.1:8080'], credentials: true,
    });
  });
  it('does not combine a wildcard with cookie credentials', () => {
    expect(corsOptions('*').credentials).toBe(false);
  });
  it('fails closed when no origin is configured', () => {
    expect(corsOptions(' , ')).toEqual({ origin: false, credentials: true });
  });
});
