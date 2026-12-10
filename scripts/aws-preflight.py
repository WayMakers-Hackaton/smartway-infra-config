#!/usr/bin/env python3
"""Read-only AWS checks before preparing a real plan. Never reads credential values."""
import argparse
import json
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--profile', default='default')
    parser.add_argument('--region', default='us-east-1')
    parser.add_argument('--expected-account-id')
    args = parser.parse_args()
    base = ['aws', '--profile', args.profile, '--region', args.region,
            '--cli-connect-timeout', '10', '--cli-read-timeout', '30']

    def query(*command):
        result = subprocess.run(base + list(command) + ['--output', 'json'],
                                capture_output=True, text=True)
        if result.returncode:
            raise RuntimeError(result.stderr.strip())
        return json.loads(result.stdout)

    try:
        identity = query('sts', 'get-caller-identity')
    except RuntimeError as error:
        print(f'Autenticação AWS indisponível: {error}', file=sys.stderr)
        return 2
    account = identity['Account']
    if args.expected_account_id and account != args.expected_account_id:
        print(f'Conta divergente: esperado {args.expected_account_id}; autenticado {account}.', file=sys.stderr)
        return 3
    report = {'profile': args.profile, 'region': args.region,
              'account_id': account, 'principal_arn': identity['Arn'],
              'read_only': True, 'checks': {}}
    commands = {
        'availability_zones': ['ec2', 'describe-availability-zones', '--filters',
                               'Name=state,Values=available', '--query', 'AvailabilityZones[].ZoneName'],
        'private_endpoint_zones': ['ec2', 'describe-vpc-endpoint-services', '--service-names',
            *[f'com.amazonaws.{args.region}.{service}' for service in ['ecr.api', 'ecr.dkr', 'logs', 'secretsmanager']],
            '--query', 'ServiceDetails[].{Service:ServiceName,Zones:AvailabilityZones}'],
        'postgres_instance_options': ['rds', 'describe-orderable-db-instance-options', '--engine', 'postgres',
            '--db-instance-class', 'db.t4g.micro', '--query',
            'OrderableDBInstanceOptions[].{Version:EngineVersion,Class:DBInstanceClass,MultiAZ:MultiAZCapable,Storage:StorageType}'],
        'effective_tag_policy': ['organizations', 'describe-effective-policy', '--policy-type', 'TAG_POLICY',
            '--target-id', account, '--query', 'EffectivePolicy.PolicyContent'],
        'direct_service_control_policies': ['organizations', 'list-policies-for-target', '--target-id', account,
            '--filter', 'SERVICE_CONTROL_POLICY', '--query', 'Policies[].{Id:Id,Name:Name}'],
    }
    for name, command in commands.items():
        try:
            value = query(*command)
            if name == 'effective_tag_policy' and isinstance(value, str):
                value = json.loads(value)
            report['checks'][name] = {'status': 'ok', 'result': value}
        except (RuntimeError, ValueError) as error:
            report['checks'][name] = {'status': 'not_verified', 'reason': str(error)}
    print(json.dumps(report, indent=2, ensure_ascii=False))
    print('Consultas somente leitura. Um plan não comprova que todas as permissões de criação serão concedidas.', file=sys.stderr)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
