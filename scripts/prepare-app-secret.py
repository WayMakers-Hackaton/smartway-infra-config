#!/usr/bin/env python3
"""Restore/import an environment's pending secret; initialize only on explicit --initialize."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('environment', choices=['develop', 'production'])
    parser.add_argument('--profile', default='smartway')
    parser.add_argument('--initialize', action='store_true')
    parser.add_argument('--status-only', action='store_true')
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    directory = root / 'environments' / args.environment
    config = json.loads((directory / 'terraform.tfvars.json').read_text())
    env = {**os.environ, 'AWS_PROFILE': args.profile, 'AWS_REGION': config['region']}

    def aws(*command, check=True):
        result = subprocess.run(['aws', *command, '--output', 'json'], env=env, capture_output=True, text=True)
        if check and result.returncode:
            raise SystemExit(result.stderr)
        return result

    identity = json.loads(aws('sts', 'get-caller-identity').stdout)
    if identity['Account'] != config['expected_account_id']:
        raise SystemExit('AWS account differs from the reviewed environment configuration')
    name = 'smartway-' + args.environment + '/app-database'
    response = aws('secretsmanager', 'describe-secret', '--secret-id', name, check=False)
    if response.returncode:
        if 'ResourceNotFoundException' not in response.stderr:
            raise SystemExit(response.stderr)
        if args.initialize:
            raise SystemExit('Apply the environment foundation before initializing its secret')
        print('No existing app secret. Terraform can create it in the foundation step.')
        return
    metadata = json.loads(response.stdout)
    arn = metadata['ARN']
    expected = f"arn:aws:secretsmanager:{config['region']}:{config['expected_account_id']}:secret:{name}-"
    if not arn.startswith(expected):
        raise SystemExit('Unexpected secret ARN')
    if args.status_only:
        print(json.dumps({'name': name, 'pending_deletion': bool(metadata.get('DeletedDate')),
                          'has_password_version': bool(metadata.get('VersionIdsToStages')),
                          'secret_value_read': False}))
        return
    if metadata.get('DeletedDate'):
        aws('secretsmanager', 'restore-secret', '--secret-id', arn)
        print('Pending deletion canceled for this environment app secret.')
    state = subprocess.run(['terraform', f'-chdir={directory}', 'state', 'list'], env=env,
                           capture_output=True, text=True)
    address = 'module.database.aws_secretsmanager_secret.app'
    if address not in state.stdout.splitlines():
        subprocess.run(['terraform', f'-chdir={directory}', 'import', '-input=false', address, arn],
                       env=env, check=True)
        print('Existing secret imported; its password was preserved.')
    if args.initialize and not metadata.get('VersionIdsToStages'):
        subprocess.run([sys.executable, str(root / 'scripts/provision-app-secret.py'), arn], env=env, check=True)
    else:
        print('Existing secret preserved. No password value was read or reset.')


if __name__ == '__main__':
    main()
