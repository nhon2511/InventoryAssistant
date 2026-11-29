import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { Test } from '@nestjs/testing';
import { createRemoteJWKSet, decodeJwt, decodeProtectedHeader, generateKeyPair, importJWK, SignJWT } from 'jose';
import { describe, expect, it } from 'vitest';
import request from 'supertest';
import { CurrentRoleController } from '../../src/auth/current-role.controller.js';
import { DatabaseBackedPrincipalProvider } from '../../src/auth/database-backed-principal.provider.js';
import { JwtAuthenticationGuard } from '../../src/auth/authentication.guard.js';
import { VERIFIED_PRINCIPAL_PROVIDER } from '../../src/inventory-contract/inventory-command.service.js';
import { SupabasePrincipalProvider } from '../../src/auth/supabase-principal.provider.js';
import { admin, assertLocalPg17 } from './target.js';

const authUrl = process.env.PHASE315_LOCAL_AUTH_URL;
const anonKey = process.env.PHASE315_LOCAL_ANON_KEY;
const serviceKey = process.env.PHASE315_LOCAL_SERVICE_ROLE_KEY;
const authApproved = process.env.PHASE315_LOCAL_AUTH_APPROVED === 'YES';
const authPort = process.env.PHASE315_LOCAL_AUTH_PORT ?? '54321';
const signingJwkPath = process.env.PHASE316_LOCAL_SIGNING_JWK_PATH;

function assertLocalAuthTarget(): URL {
  if (!authApproved || !authUrl || !anonKey || !serviceKey) {
    throw new Error(
      'Explicit local Supabase Auth rehearsal configuration is required',
    );
  }
  let url: URL;
  try {
    url = new URL(authUrl);
  } catch {
    throw new Error('Local Supabase Auth URL is invalid');
  }
  if (
    url.protocol !== 'http:' ||
    !['127.0.0.1', 'localhost'].includes(url.hostname) ||
    url.port !== authPort ||
    url.username ||
    url.password ||
    url.pathname !== '/' ||
    url.search ||
    url.hash
  ) {
    throw new Error('Local Supabase Auth target failed loopback guard');
  }
  return url;
}

async function authRequest(
  path: string,
  key: string,
  body: unknown,
  method = 'POST',
) {
  return fetch(`${assertLocalAuthTarget().origin}/auth/v1/${path}`, {
    method,
    headers: {
      apikey: key,
      authorization: `Bearer ${key}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(10_000),
    cache: 'no-store',
  });
}

describe.skipIf(!authApproved || !authUrl || !anonKey || !serviceKey || !signingJwkPath)(
  'Supabase Auth signup trigger on isolated local PostgreSQL 17',
  () => {
    it('creates one STAFF profile/registry row, ignores client roles, survives confirmation/retry, and rolls back provisioning failures', async () => {
      await assertLocalPg17();
      const suffix = randomUUID();
      const email = `g315-${suffix}@example.invalid`;
      const password = `Synthetic-${randomUUID()}-9!`;

      const signup = await authRequest('signup', anonKey!, {
        email,
        password,
        data: {
          full_name: 'Synthetic WMS User',
          phone_number: '555-0100',
          role: 'ADMIN',
          wms_role: 'ADMIN',
        },
      });
      if (!signup.ok)
        throw new Error(`Synthetic signup failed with status ${signup.status}`);
      const signupBody = (await signup.json()) as {
        id?: string;
        user?: { id?: string };
        access_token?: string;
      };
      const userId = signupBody.user?.id ?? signupBody.id;
      if (!userId)
        throw new Error('Local Auth signup response omitted its user ID');

      const initial = await admin.$queryRaw<
        Array<{
          profile_count: bigint;
          role_count: bigint;
          profile_name: string | null;
          profile_role: string | null;
          phone_number: string | null;
          trusted_role: string | null;
          assignment_source: string | null;
          granted_by: string | null;
          definer: boolean;
          owner: string;
          pinned_search_path: boolean;
          anon_execute: boolean;
          authenticated_execute: boolean;
          service_role_execute: boolean;
          trigger_count: bigint;
        }>
      >`
        SELECT
          (SELECT count(*) FROM public.profiles WHERE id = ${userId}::uuid) AS profile_count,
          (SELECT count(*) FROM public.trusted_user_roles WHERE user_id = ${userId}::uuid) AS role_count,
          p.full_name AS profile_name, p.role AS profile_role, p.phone_number,
          r.role AS trusted_role, r.assignment_source, r.granted_by::text AS granted_by,
          f.prosecdef AS definer, pg_catalog.pg_get_userbyid(f.proowner) AS owner,
          'search_path=""' = ANY(f.proconfig) AS pinned_search_path,
          pg_catalog.has_function_privilege('anon', f.oid, 'EXECUTE') AS anon_execute,
          pg_catalog.has_function_privilege('authenticated', f.oid, 'EXECUTE') AS authenticated_execute,
          pg_catalog.has_function_privilege('service_role', f.oid, 'EXECUTE') AS service_role_execute,
          (SELECT count(*) FROM pg_catalog.pg_trigger t
            WHERE t.tgrelid = 'auth.users'::regclass
              AND t.tgname = 'wms_provision_auth_signup_user'
              AND NOT t.tgisinternal) AS trigger_count
        FROM public.profiles p
        JOIN public.trusted_user_roles r ON r.user_id = p.id
        CROSS JOIN pg_catalog.pg_proc f
        JOIN pg_catalog.pg_namespace n ON n.oid = f.pronamespace
          AND n.nspname = 'public' AND f.proname = 'provision_auth_signup_user'
        WHERE p.id = ${userId}::uuid
      `;
      expect(initial).toHaveLength(1);
      expect(initial[0]).toMatchObject({
        profile_count: 1n,
        role_count: 1n,
        profile_name: 'Synthetic WMS User',
        profile_role: 'STAFF',
        phone_number: '555-0100',
        trusted_role: 'STAFF',
        assignment_source: 'SYSTEM_SIGNUP',
        granted_by: null,
        definer: true,
        owner: 'postgres',
        pinned_search_path: true,
        anon_execute: false,
        authenticated_execute: false,
        service_role_execute: false,
        trigger_count: 1n,
      });

      // A retry with the same email and Auth confirmation (an update, not an
      // insert into auth.users) must not make another profile/role assignment.
      const retry = await authRequest('signup', anonKey!, {
        email,
        password,
        data: { full_name: 'Changed Synthetic Name', wms_role: 'MANAGER' },
      });
      if (retry.ok) await retry.json();
      const retryCounts = await admin.$queryRaw<
        Array<{ profiles: bigint; roles: bigint }>
      >`
        SELECT
          (SELECT count(*) FROM public.profiles WHERE id = ${userId}::uuid) AS profiles,
          (SELECT count(*) FROM public.trusted_user_roles WHERE user_id = ${userId}::uuid) AS roles
      `;
      expect(retryCounts[0]).toEqual({ profiles: 1n, roles: 1n });

      // Confirmation changes Auth state without firing the AFTER INSERT trigger.
      const confirm = await authRequest(
        `admin/users/${userId}`,
        serviceKey!,
        {
          email_confirm: true,
        },
        'PUT',
      );
      if (!confirm.ok)
        throw new Error(
          `Synthetic confirmation failed with status ${confirm.status}`,
        );
      await confirm.arrayBuffer();
      const signIn = await authRequest('token?grant_type=password', anonKey!, {
        email,
        password,
      });
      if (!signIn.ok)
        throw new Error(
          `Synthetic local sign-in failed with status ${signIn.status}`,
        );
      const session = (await signIn.json()) as { access_token?: string };
      const accessToken = session.access_token;
      if (!accessToken)
        throw new Error('Local Auth sign-in did not issue a session');

      const finalCounts = await admin.$queryRaw<
        Array<{ profiles: bigint; roles: bigint }>
      >`
        SELECT
          (SELECT count(*) FROM public.profiles WHERE id = ${userId}::uuid) AS profiles,
          (SELECT count(*) FROM public.trusted_user_roles WHERE user_id = ${userId}::uuid) AS roles
      `;
      expect(finalCounts[0]).toEqual({ profiles: 1n, roles: 1n });

      const issuer = decodeJwt(accessToken).iss;
      const protectedHeader = decodeProtectedHeader(accessToken);
      if (typeof issuer !== 'string' || typeof protectedHeader.kid !== 'string') {
        throw new Error('Local Auth token omitted issuer or key ID');
      }
      const parsedSigningKeys = JSON.parse(await readFile(signingJwkPath!, 'utf8')) as Array<JsonWebKey & { kid: string }>;
      const signingJwk = parsedSigningKeys[0];
      if (!signingJwk) throw new Error('Local Auth signing key file has no key');
      if (signingJwk.kid !== protectedHeader.kid) {
        throw new Error('Configured local signing key does not match Auth token key ID');
      }
      const signingKey = await importJWK({ ...signingJwk, key_ops: ['sign'] }, 'ES256');
      const jwtVerifier = new SupabasePrincipalProvider({
        projectUrl: authUrl!,
        mode: 'jwks',
        jwks: createRemoteJWKSet(new URL(`${authUrl!.replace(/\/$/, '')}/auth/v1/.well-known/jwks.json`)),
        allowInsecureLocalAuthForTests: true,
      });
      const forgedKeyPair = await generateKeyPair('ES256');
      const now = Math.floor(Date.now() / 1000);
      const tokenWithClaims = (claims: { iss?: string; aud?: string; exp?: number }, key = signingKey) => {
        const builder = new SignJWT({ role: 'authenticated', ...claims })
          .setProtectedHeader({ alg: 'ES256', kid: protectedHeader.kid!, typ: 'JWT' })
          .setSubject(userId)
          .setIssuedAt(now);
        if (!('iss' in claims)) builder.setIssuer(issuer);
        if (!('aud' in claims)) builder.setAudience('authenticated');
        if (!('exp' in claims)) builder.setExpirationTime(now + 300);
        return builder.sign(key);
      };
      expect((await jwtVerifier.verifyAccessToken(accessToken)).subjectId).toBe(userId);
      await expect(jwtVerifier.verifyAccessToken(await tokenWithClaims({}, forgedKeyPair.privateKey))).rejects.toThrow();
      await expect(jwtVerifier.verifyAccessToken(await tokenWithClaims({ iss: `${issuer}/wrong` }))).rejects.toThrow();
      await expect(jwtVerifier.verifyAccessToken(await tokenWithClaims({ aud: 'wrong-audience' }))).rejects.toThrow();
      await expect(jwtVerifier.verifyAccessToken(await tokenWithClaims({ exp: now - 1 }))).rejects.toThrow();
      const principalProvider = new DatabaseBackedPrincipalProvider(
        jwtVerifier,
        admin as never,
      );
      const moduleRef = await Test.createTestingModule({
        controllers: [CurrentRoleController],
        providers: [
          JwtAuthenticationGuard,
          { provide: VERIFIED_PRINCIPAL_PROVIDER, useValue: principalProvider },
        ],
      }).compile();
      const app = moduleRef.createNestApplication();
      app.setGlobalPrefix('api/v1');
      await app.init();
      try {
        const response = await request(app.getHttpServer())
          .get('/api/v1/auth/me/role')
          .set('Authorization', `Bearer ${accessToken}`)
          .expect(200);
        expect(response.body).toEqual({ role: 'STAFF' });
      } finally {
        await app.close();
      }

      const failureEmail = `g315-rollback-${randomUUID()}@example.invalid`;
      await admin.$executeRawUnsafe(`
        CREATE FUNCTION public.g315_fail_system_signup() RETURNS trigger
        LANGUAGE plpgsql AS $$ BEGIN
          IF NEW.assignment_source = 'SYSTEM_SIGNUP' THEN
            RAISE EXCEPTION 'synthetic role provisioning failure';
          END IF;
          RETURN NEW;
        END $$
      `);
      await admin.$executeRawUnsafe(`
        CREATE TRIGGER g315_fail_system_signup
        BEFORE INSERT ON public.trusted_user_roles
        FOR EACH ROW EXECUTE FUNCTION public.g315_fail_system_signup()
      `);
      try {
        const failed = await authRequest('signup', anonKey!, {
          email: failureEmail,
          password,
          data: { full_name: 'Synthetic Rollback User' },
        });
        if (failed.ok) await failed.arrayBuffer();
        expect(failed.ok).toBe(false);
        const rolledBack = await admin.$queryRaw<
          Array<{
            users: bigint;
            profiles: bigint;
            roles: bigint;
          }>
        >`
          SELECT
            (SELECT count(*) FROM auth.users WHERE email = ${failureEmail}) AS users,
            (SELECT count(*) FROM public.profiles p JOIN auth.users u ON u.id = p.id WHERE u.email = ${failureEmail}) AS profiles,
            (SELECT count(*) FROM public.trusted_user_roles r JOIN auth.users u ON u.id = r.user_id WHERE u.email = ${failureEmail}) AS roles
        `;
        expect(rolledBack[0]).toEqual({ users: 0n, profiles: 0n, roles: 0n });
      } finally {
        await admin.$executeRawUnsafe(
          'DROP TRIGGER IF EXISTS g315_fail_system_signup ON public.trusted_user_roles',
        );
        await admin.$executeRawUnsafe(
          'DROP FUNCTION IF EXISTS public.g315_fail_system_signup()',
        );
      }
    }, 60_000);
  },
);
