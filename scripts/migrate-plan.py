#!/usr/bin/env python3
"""Run the proposed migration image privately BEFORE applying the reviewed plan.
Requires bootstrap application definitions already provisioned with start_service=false.
Never logs secret values or the full plan. No migration rollback is attempted.
"""
import json, subprocess, sys

def run(*args):
    return subprocess.check_output(args, text=True)

def aws(*args):
    return json.loads(run('aws', *args, '--output', 'json'))

def resources(module):
    yield from module.get('resources', [])
    for child in module.get('child_modules', []):
        yield from resources(child)

def main():
    directory, plan = sys.argv[1:]
    doc = json.loads(run('terraform', f'-chdir={directory}', 'show', '-json', plan))
    planned = list(resources(doc['planned_values']['root_module']))
    migration = next((r['values'] for r in planned if r['type']=='aws_ecs_task_definition' and r['name']=='migration'), None)
    if migration is None:
        variables = doc.get('variables', {})
        environment = variables.get('environment', {}).get('value')
        startup_mvp = environment == 'develop' or (
            environment == 'production' and variables.get('availability_mode', {}).get('value') == 'mvp')
        if variables.get('database_initialization', {}).get('value') == 'startup' and startup_mvp:
            print('MVP uses application startup SQL. Database role bootstrap must already be completed.')
            return
        raise SystemExit('No migration task in reviewed plan; use the documented initial bootstrap procedure.')
    definitions = json.loads(migration['container_definitions'])
    image = definitions[0]['image']
    if '@sha256:' not in image:
        raise SystemExit('Migration requires immutable image')
    # Only an image rollout is automated. IAM/network/credentials changes require staged bootstrap.
    current = aws('ecs','describe-task-definition','--task-definition',migration['family'])['taskDefinition']
    expected = json.loads(json.dumps(definitions))
    actual = json.loads(json.dumps(current['containerDefinitions']))
    def relevant(items):
        result = []
        for item in items:
            logs = item.get('logConfiguration', {})
            result.append({'name': item['name'], 'entryPoint': item.get('entryPoint', []), 'command': item.get('command', []),
                'environment': sorted(item.get('environment', []), key=lambda x: x['name']),
                'secrets': sorted(item.get('secrets', []), key=lambda x: x['name']),
                'logs': {'logDriver': logs.get('logDriver'), 'options': logs.get('options', {}),
                         'secretOptions': logs.get('secretOptions', [])}})
        return result
    if relevant(expected) != relevant(actual):
        raise SystemExit('Migration configuration changed: review and provision stopped definitions first.')
    for field in ('execution_role_arn','task_role_arn'):
        if migration.get(field) != current.get({'execution_role_arn':'executionRoleArn','task_role_arn':'taskRoleArn'}[field]):
            raise SystemExit('Migration IAM changed: staged bootstrap required')
    for c in current['containerDefinitions']:
        c['image'] = image
    fields = ['family','taskRoleArn','executionRoleArn','networkMode','containerDefinitions','volumes','placementConstraints','requiresCompatibilities','cpu','memory','runtimePlatform','ephemeralStorage']
    request = {k: current[k] for k in fields if k in current}
    request['containerDefinitions'] = definitions
    request['cpu'] = migration['cpu']
    request['memory'] = migration['memory']
    registered = aws('ecs','register-task-definition','--cli-input-json',json.dumps(request))['taskDefinition']['taskDefinitionArn']
    def output(name):
        return json.loads(run('terraform', f'-chdir={directory}', 'output','-json',name))
    network = {'awsvpcConfiguration':{'subnets':output('private_subnets'), 'securityGroups':[output('app_security_group')], 'assignPublicIp':'DISABLED'}}
    result = aws('ecs','run-task','--cluster',output('cluster'),'--task-definition',registered,
        '--launch-type','FARGATE','--network-configuration',json.dumps(network))
    if result.get('failures') or len(result.get('tasks',[])) != 1:
        raise SystemExit('ECS could not start the migration task')
    task = result['tasks'][0]['taskArn']
    subprocess.run(['aws','ecs','wait','tasks-stopped','--cluster',output('cluster'),'--tasks',task],check=True)
    stopped = aws('ecs','describe-tasks','--cluster',output('cluster'),'--tasks',task)['tasks'][0]
    if any(c.get('exitCode',1) != 0 for c in stopped['containers']):
        raise SystemExit('Migration failed; inspect private CloudWatch logs. API deployment aborted.')
    print('Controlled migration completed successfully.')
if __name__ == '__main__': main()
