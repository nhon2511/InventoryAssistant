import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { describe, expect, it } from 'vitest';

describe('Nest CLI glob dependency security regression', () => {
  it('compiles long wildcard-only paths without quadratic exhaustion', () => {
    const code = `
      const {createRequire}=require('node:module');
      const cliRequire=createRequire(require.resolve('@nestjs/cli/package.json'));
      const {Minimatch}=cliRequire('minimatch');
      const pattern=Array(32000).fill('*').join('/');
      const compiled=new Minimatch(pattern);
      if(!new Minimatch('src/**/*.ts').match('src/orders/order.ts'))process.exit(2);
      if(compiled.set.length!==1)process.exit(3);
      console.log('safe');
    `;
    expect(execFileSync(process.execPath, ['-e',code], {
      cwd:process.cwd(),timeout:5000,encoding:'utf8',
    }).trim()).toBe('safe');
  },7000);
});

describe('Effect dependency security regression', () => {
  it('rejects the TemplateLiteral ReDoS input within a bounded child process', () => {
    // GHSA-7589-6fvf-x4pw: isolate the probe so a vulnerable reinstall cannot
    // block the test worker. Before the patch this input takes ~15 seconds.
    const code = `
      import * as S from 'effect/Schema';
      const schema = S.TemplateLiteral(S.String, ':', S.String, ':', S.String, 'X');
      if (!S.is(schema)('a:b:cX')) process.exit(2);
      if (S.is(schema)(':'.repeat(5000))) process.exit(3);
      console.log('safe');
    `;
    const output = execFileSync(process.execPath, ['--input-type=module', '-e', code], {
      cwd: process.cwd(), timeout: 5000, encoding: 'utf8',
    });
    expect(output.trim()).toBe('safe');
  }, 7000);
});

describe('Mau HTTP dependency security regression', () => {
  it('preserves custom TLS certificate verification through Agent to each origin', async () => {
    // GHSA-2m5v-pch6-74hx: the vulnerable Agent JSON clone drops this callback.
    // Resolve Mau's actual dependency, including when npm nests the override.
    const require = createRequire(import.meta.url);
    const mauRequire = createRequire(require.resolve('@nestjs/mau/package.json'));
    const { Agent, MockAgent } = mauRequire('undici');
    const mock = new MockAgent();
    mock.disableNetConnect();
    const rejection = new Error('synthetic certificate pin rejection');
    const checkServerIdentity = () => rejection;
    let forwarded: typeof checkServerIdentity | undefined;
    const agent = new Agent({
      tls: { checkServerIdentity },
      factory(origin: string, options: { tls?: { checkServerIdentity?: typeof checkServerIdentity } }) {
        forwarded = options.tls?.checkServerIdentity;
        const pool = mock.get(origin);
        pool.intercept({ path: '/', method: 'GET' }).reply(200, { compatible: true });
        return pool;
      },
    });
    try {
      const response = await agent.request({ origin: 'https://example.invalid', path: '/', method: 'GET' });
      expect(await response.body.json()).toEqual({ compatible: true });
      expect(forwarded).toBe(checkServerIdentity);
      expect(forwarded?.()).toBe(rejection);
    } finally {
      await agent.close();
    }
  });
});
