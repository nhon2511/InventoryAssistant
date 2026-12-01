import {
  ServiceUnavailableException,
  UnauthorizedException,
  type ExecutionContext,
} from '@nestjs/common';
import {
  JwtAuthenticationGuard,
  type AuthenticatedRequest,
} from './authentication.guard.js';

function context(request: AuthenticatedRequest) {
  return {
    switchToHttp: () => ({ getRequest: () => request }),
  } as ExecutionContext;
}

describe('authentication error classification', () => {
  it('rejects a missing token before invoking the provider', async () => {
    const verifyAccessToken = vi.fn();
    await expect(
      new JwtAuthenticationGuard({ verifyAccessToken }).canActivate(
        context({ headers: {} }),
      ),
    ).rejects.toBeInstanceOf(UnauthorizedException);
    expect(verifyAccessToken).not.toHaveBeenCalled();
  });
  it('keeps invalid tokens as sanitized 401', async () => {
    const guard = new JwtAuthenticationGuard({
      verifyAccessToken: vi
        .fn()
        .mockRejectedValue(new Error('private verification detail')),
    });
    await expect(
      guard.canActivate(
        context({ headers: { authorization: 'Bearer aaa.bbb.ccc' } }),
      ),
    ).rejects.toThrow('Authentication required');
  });
  it('preserves 503 for a verified identity whose role database is unavailable', async () => {
    const guard = new JwtAuthenticationGuard({
      verifyAccessToken: vi
        .fn()
        .mockRejectedValue(
          new ServiceUnavailableException(
            'Role authority is temporarily unavailable.',
          ),
        ),
    });
    await expect(
      guard.canActivate(
        context({ headers: { authorization: 'Bearer aaa.bbb.ccc' } }),
      ),
    ).rejects.toBeInstanceOf(ServiceUnavailableException);
  });
});
