#!/usr/bin/env python3
"""Allow only image rollouts in the explicitly selected, already-running environment."""
import argparse
import json
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory')
    parser.add_argument('plan')
    parser.add_argument('--environment', choices=['develop', 'production'], default='develop')
    args = parser.parse_args()
    directory, plan = args.directory, args.plan
    doc = json.loads(subprocess.check_output(['terraform', f'-chdir={directory}', 'show', '-json', plan], text=True))
    inputs = {name: item['value'] for name, item in doc['variables'].items()}
    if inputs['environment'] != args.environment or not inputs['start_service'] or not inputs['enable_application']:
        raise SystemExit('This workflow only updates an already-running ' + args.environment + ' API')
    if inputs['database_initialization'] != 'startup' or inputs['desired_count'] != 1 or inputs['max_count'] != 1:
        raise SystemExit('The current rollout requires the single-task startup MVP')
    addresses = {
        'module.application[0].aws_ecs_task_definition.api',
        'module.application[0].aws_ecs_service.this',
    }
    total = 0
    for resource in doc.get('resource_changes', []):
        change = resource['change']
        if change['actions'] == ['no-op'] or resource.get('mode') == 'data':
            continue
        if resource['address'] not in addresses:
            raise SystemExit('Staged operator deployment required: ' + resource['address'])
        before, after = change.get('before'), change.get('after')
        # A failed create-before-destroy apply can leave a previous revision deposed.
        # With skip_destroy the provider only forgets this entry; ECS retains the revision.
        if (resource['type'] == 'aws_ecs_task_definition' and resource.get('deposed')
                and change['actions'] == ['delete'] and after is None
                and before and before.get('skip_destroy') is True):
            total += 1
            continue
        if not before or not after:
            raise SystemExit('CI cannot create or remove existing resources: ' + resource['address'] + ' ' + repr(change['actions']))
        if resource['type'] == 'aws_ecs_task_definition':
            if after.get('skip_destroy') is not True:
                raise SystemExit('Previous API revisions must be retained for rollback')
            for key in ['execution_role_arn', 'task_role_arn', 'cpu', 'memory', 'network_mode', 'runtime_platform', 'volume']:
                if before.get(key) != after.get(key):
                    raise SystemExit('Task configuration changed: ' + key)
            ignored = {'arn', 'arn_without_revision', 'revision', 'id', 'container_definitions', 'skip_destroy'}
            old_settings = {k: v for k, v in before.items() if k not in ignored}
            new_settings = {k: v for k, v in after.items() if k not in ignored}
            # AWS returns empty strings/maps for unset optional settings. A fresh
            # registration also computes the default (disabled) fault injection.
            for settings in (old_settings, new_settings):
                for key in ('ipc_mode', 'pid_mode'):
                    settings[key] = settings.get(key) or None
                settings['tags'] = settings.get('tags') or {}
            if before.get('enable_fault_injection') is False and change.get('after_unknown', {}).get('enable_fault_injection') is True:
                new_settings['enable_fault_injection'] = False
            if old_settings != new_settings:
                raise SystemExit('Task settings changed beyond the API image')
            previous, proposed = json.loads(before['container_definitions']), json.loads(after['container_definitions'])
            if len(previous) != 1 or len(proposed) != 1 or proposed[0]['name'] != 'api':
                raise SystemExit('Expected exactly one API container')
            old, new = previous[0], proposed[0]
            for container in [old, new]:
                container.setdefault('cpu', 0)
                for key in ['command', 'entryPoint', 'mountPoints', 'portMappings', 'systemControls', 'volumesFrom']:
                    container.setdefault(key, [])
                for key in ['environment', 'secrets']:
                    container[key] = sorted(container.get(key, []), key=lambda item: item['name'])
                if container.get('logConfiguration'):
                    container['logConfiguration'].setdefault('secretOptions', [])
            if not new['image'].endswith('@' + inputs['image_digest']):
                raise SystemExit('Task does not select the approved image digest')
            old.pop('image', None)
            new.pop('image', None)
            if old != new:
                raise SystemExit('Container configuration changed; staged operator deployment required')
        else:
            if change['actions'] != ['update']:
                raise SystemExit('The ECS service must be updated in place')
            if {k: v for k, v in before.items() if k != 'task_definition'} != {k: v for k, v in after.items() if k != 'task_definition'}:
                raise SystemExit('Service configuration changed beyond the task definition')
        total += 1
    print(f'Approved {args.environment} image rollout: {total} resource changes; foundation, IAM and database preserved.')


if __name__ == '__main__':
    main()
