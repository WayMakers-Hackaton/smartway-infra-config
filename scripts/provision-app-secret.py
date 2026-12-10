#!/usr/bin/env python3
"""Explicit one-time initialization of empty app secret. No secret in CLI args/stdout/state."""
import json, secrets, subprocess, sys, tempfile
from pathlib import Path
arn = sys.argv[1]
metadata = json.loads(subprocess.check_output(['aws','secretsmanager','describe-secret','--secret-id',arn],text=True))
if metadata.get('VersionIdsToStages'):
    raise SystemExit('Secret already provisioned. Use the documented coordinated rotation procedure.')
payload = json.dumps({'SecretId':arn,'SecretString':json.dumps({'password':secrets.token_urlsafe(36)})})
with tempfile.TemporaryDirectory(prefix='smartway-app-secret-') as directory:
    request = Path(directory) / 'request.json'
    request.write_text(payload)
    request.chmod(0o600)
    subprocess.run(['aws','secretsmanager','put-secret-value','--cli-input-json',f'file://{request}'],stdout=subprocess.DEVNULL,check=True)
print('Application credential initialized; run the configured private database bootstrap or migration task next.')
