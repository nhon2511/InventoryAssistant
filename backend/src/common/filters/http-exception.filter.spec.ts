import { HttpException, HttpStatus, type ArgumentsHost } from '@nestjs/common';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { AllExceptionsFilter } from './http-exception.filter.js';

describe('AllExceptionsFilter', () => {
  let filter: AllExceptionsFilter;

  beforeEach(() => {
    filter = new AllExceptionsFilter();
  });

  it.each([
    new Error('postgresql://private-user:private-password@private-host/db'),
    new TypeError('private SDK credential and query detail'),
    'private thrown string',
  ])('sanitizes unexpected failures while preserving HTTP 500', (exception) => {
    const status = vi.fn().mockReturnThis();
    const json = vi.fn();
    const host = {
      switchToHttp: () => ({
        getResponse: () => ({ status, json }),
        getRequest: () => ({ method: 'GET', url: '/test' }),
      }),
    } as unknown as ArgumentsHost;
    filter.catch(exception, host);
    expect(status).toHaveBeenCalledWith(500);
    expect(json).toHaveBeenCalledWith(expect.objectContaining({
      statusCode: 500,
      message: 'Internal server error',
      error: 'InternalServerError',
    }));
    expect(JSON.stringify(json.mock.calls)).not.toContain('private');
  });

  it('should format HttpException correctly', () => {
    const statusMock = vi.fn().mockReturnThis();
    const jsonMock = vi.fn();
    const hostMock = {
      switchToHttp: () => ({
        getResponse: () => ({ status: statusMock, json: jsonMock }),
        getRequest: () => ({ method: 'GET', url: '/test' }),
      }),
    };

    const exception = new HttpException('Forbidden', HttpStatus.FORBIDDEN);
    filter.catch(exception, hostMock as any);

    expect(statusMock).toHaveBeenCalledWith(403);
    expect(jsonMock).toHaveBeenCalledWith(
      expect.objectContaining({
        success: false,
        statusCode: 403,
        message: 'Forbidden',
        path: '/test',
      }),
    );
  });
});
