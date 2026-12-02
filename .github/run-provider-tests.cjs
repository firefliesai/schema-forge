const { spawnSync } = require('node:child_process');

async function exchange(audience, endpoint, fields, assertionField) {
  const oidcUrl = new URL(process.env.ACTIONS_ID_TOKEN_REQUEST_URL);
  oidcUrl.searchParams.set('audience', audience);
  const oidc = await fetch(oidcUrl, {
    headers: { Authorization: `Bearer ${process.env.ACTIONS_ID_TOKEN_REQUEST_TOKEN}` },
    redirect: 'error',
  });
  if (!oidc.ok) throw new Error(`GitHub OIDC request failed (HTTP ${oidc.status})`);
  const { value: assertion } = await oidc.json();
  if (!assertion) throw new Error('GitHub OIDC response had no assertion');

  const response = await fetch(endpoint, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ ...fields, [assertionField]: assertion }),
    redirect: 'error',
  });
  if (!response.ok) throw new Error(`Provider token exchange failed (HTTP ${response.status})`);
  const { access_token: token } = await response.json();
  if (typeof token !== 'string' || !token || /\s/.test(token)) {
    throw new Error('Provider exchange did not return a valid bearer');
  }
  console.log(`::add-mask::${token.replaceAll('%', '%25')}`);
  return token;
}

async function main() {
  const env = { ...process.env };
  if (env.OPENAI_IDENTITY_PROVIDER_ID && env.OPENAI_SERVICE_ACCOUNT_ID) {
    env.OPENAI_API_KEY = await exchange('https://api.openai.com/v1', 'https://auth.openai.com/oauth/token', {
      grant_type: 'urn:ietf:params:oauth:grant-type:token-exchange',
      subject_token_type: 'urn:ietf:params:oauth:token-type:jwt',
      identity_provider_id: env.OPENAI_IDENTITY_PROVIDER_ID,
      service_account_id: env.OPENAI_SERVICE_ACCOUNT_ID,
    }, 'subject_token');
  }
  if (env.ANTHROPIC_FEDERATION_RULE_ID && env.ANTHROPIC_ORGANIZATION_ID) {
    delete env.ANTHROPIC_API_KEY;
    env.ANTHROPIC_AUTH_TOKEN = await exchange('https://api.anthropic.com', 'https://api.anthropic.com/v1/oauth/token', {
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      federation_rule_id: env.ANTHROPIC_FEDERATION_RULE_ID,
      organization_id: env.ANTHROPIC_ORGANIZATION_ID,
      service_account_id: env.ANTHROPIC_SERVICE_ACCOUNT_ID || undefined,
      workspace_id: env.ANTHROPIC_WORKSPACE_ID || undefined,
    }, 'assertion');
  }
  delete env.ACTIONS_ID_TOKEN_REQUEST_TOKEN;
  delete env.ACTIONS_ID_TOKEN_REQUEST_URL;
  const tests = spawnSync('npm', ['test'], { env, stdio: 'inherit' });
  process.exitCode = tests.status ?? 1;
}

main().catch(() => {
  console.error('Could not prepare provider credentials for tests');
  process.exitCode = 1;
});
