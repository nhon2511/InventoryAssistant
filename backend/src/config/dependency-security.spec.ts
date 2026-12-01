import { execFileSync } from 'node:child_process';
import { describe, expect, it } from 'vitest';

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
