#!/usr/bin/env python3
"""Read-only verification of the foundation; does not connect to SQL or read secret values."""
import argparse
import json
import os
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory')
    parser.add_argument('--profile', default='smartway')
    parser.add_argument('--region', default='us-east-1')
    parser.add_argument('--expected-account-id', required=True)
    args = parser.parse_args()

    def aws(*command):
        return json.loads(subprocess.check_output(['aws', '--profile', args.profile, '--region', args.region,
                                                   *command, '--output', 'json'], text=True))

    identity = aws('sts', 'get-caller-identity')
    if identity['Account'] != args.expected_account_id:
        raise SystemExit('AWS account does not match the expected account')
    state = json.loads(subprocess.check_output(['terraform', f'-chdir={args.directory}', 'show', '-json'], text=True,
                                              env={**os.environ, 'AWS_PROFILE': args.profile}))

    def resources(module):
        yield from module.get('resources', [])
        for child in module.get('child_modules', []):
            yield from resources(child)

    items = list(resources(state['values']['root_module']))

    def one(kind, name):
        matches = [item['values'] for item in items if item['type'] == kind and item['name'] == name]
        if len(matches) != 1:
            raise SystemExit(f'Expected one managed {kind}.{name}')
        return matches[0]

    def require(condition, message):
        if not condition:
            raise SystemExit(message)

    db_resource = one('aws_db_instance', 'this')
    db = aws('rds', 'describe-db-instances', '--db-instance-identifier', db_resource['identifier'])['DBInstances'][0]
    require(db['DBInstanceStatus'] == 'available', 'Database is not available')
    require(db['PubliclyAccessible'] is False and db['StorageEncrypted'] is True, 'RDS must be private and encrypted')
    require(db['BackupRetentionPeriod'] >= 1, 'Automated backups must be enabled')
    require(db.get('MasterUserSecret', {}).get('SecretStatus') == 'active', 'Managed master secret is not active')
    app_sg = one('aws_security_group', 'app')['id']
    db_sg = one('aws_security_group', 'db')['id']
    require({x['VpcSecurityGroupId'] for x in db['VpcSecurityGroups']} == {db_sg}, 'Unexpected RDS security group')
    sg = aws('ec2', 'describe-security-groups', '--group-ids', db_sg)['SecurityGroups'][0]
    rules = sg['IpPermissions']
    require(len(rules) == 1, 'Unexpected database ingress rules')
    rule = rules[0]
    require(rule.get('FromPort') == 5432 and rule.get('ToPort') == 5432 and rule.get('IpProtocol') == 'tcp',
            'Database ingress must be PostgreSQL only')
    require(not rule.get('IpRanges') and not rule.get('Ipv6Ranges') and not rule.get('PrefixListIds'),
            'Database must not accept CIDR-based ingress')
    require({x['GroupId'] for x in rule.get('UserIdGroupPairs', [])} == {app_sg},
            'Database must accept ingress only from the backend group')
    endpoints = [item['values'] for item in items if item['type'] == 'aws_vpc_endpoint']
    network = next((item['values']['outputs']['network'] for item in items if item['type'] == 'terraform_remote_state' and item['name'] == 'network'), None)
    endpoint_ids = [x['id'] for x in endpoints] if endpoints else network['endpoint_ids']
    endpoint_az_count = 2 if endpoints else network['endpoint_az_count']
    live = aws('ec2', 'describe-vpc-endpoints', '--vpc-endpoint-ids', *endpoint_ids)['VpcEndpoints']
    require(len(live) == 5 and all(x['State'] == 'available' for x in live), 'All five endpoints must be available')
    interfaces = [x for x in live if x['VpcEndpointType'] == 'Interface']
    require(len(interfaces) == 4 and all(len(x['SubnetIds']) == endpoint_az_count and x.get('PrivateDnsEnabled') for x in interfaces),
            'Interface endpoints must have private DNS and the configured AZ count')
    repository = one('aws_ecr_repository', 'this')
    ecr = aws('ecr', 'describe-repositories', '--repository-names', repository['name'])['repositories'][0]
    require(ecr['imageTagMutability'] == 'IMMUTABLE', 'ECR tags must be immutable')
    alarm_resource = one('aws_cloudwatch_metric_alarm', 'db_storage')
    alarms = aws('cloudwatch', 'describe-alarms', '--alarm-names', alarm_resource['alarm_name'])['MetricAlarms']
    require(len(alarms) == 1, 'Database storage alarm must exist')
    alarm = alarms[0]
    dimensions = {x['Name']: x['Value'] for x in alarm['Dimensions']}
    require(dimensions.get('DBInstanceIdentifier') == db['DBInstanceIdentifier'],
            'CloudWatch alarm must use the database identifier, not the internal resource ID')
    print(json.dumps({'account_id': identity['Account'], 'region': args.region,
                      'database': {'status': db['DBInstanceStatus'], 'public': db['PubliclyAccessible'],
                                   'encrypted': db['StorageEncrypted'], 'engine_version': db['EngineVersion'],
                                   'multi_az': db['MultiAZ'], 'backup_retention_days': db['BackupRetentionPeriod']},
                      'database_ingress': 'backend security group only, TCP 5432',
                      'available_endpoints': len(live), 'interface_endpoint_az_associations':
                      sum(len(x['SubnetIds']) for x in interfaces), 'ecr_tags': ecr['imageTagMutability'],
                      'database_alarm': {'name': alarm['AlarmName'], 'dimensions': dimensions,
                                         'notification_actions': len(alarm.get('AlarmActions', []))},
                      'sql_tested': False, 'secret_values_read': False}, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
