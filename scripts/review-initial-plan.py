#!/usr/bin/env python3
"""Summarize a saved initial plan without printing secrets or full resource bodies."""
import argparse
import collections
import json
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', help='Terraform root: bootstrap or environments/develop')
    parser.add_argument('plan', help='Absolute path to the saved plan file')
    args = parser.parse_args()
    raw = subprocess.check_output(['terraform', f'-chdir={args.directory}', 'show', '-json', args.plan], text=True)
    plan = json.loads(raw)
    expected = plan.get('variables', {}).get('expected_account_id', {}).get('value')
    if not expected:
        raise SystemExit('Plan has no expected_account_id guard')
    changes = [c for c in plan.get('resource_changes', []) if c.get('mode') == 'managed']
    failures = []
    summary = collections.Counter()
    for item in changes:
        actions = item['change']['actions']
        summary[','.join(actions)] += 1
        if any(a in actions for a in ['delete', 'update']):
            failures.append(f"{item['address']}: initial test must not change existing resources ({actions})")
        if 'create' not in actions or not item['type'].startswith('aws_'):
            continue
        values = item['change'].get('after') or {}
        # Only resources supporting tags_all have provider default tags to inspect.
        if 'tags_all' in values:
            tags = values.get('tags_all') or {}
            for key in ['Owner', 'ManagedBy', 'Project', 'Environment', 'SmartWayEnvironment']:
                if not tags.get(key):
                    failures.append(f"{item['address']}: missing {key}")
            if tags.get('Project') != 'SmartWay':
                failures.append(f"{item['address']}: unexpected Project tag")
        if item['type'] == 'aws_db_instance' and values.get('publicly_accessible') is not False:
            failures.append(f"{item['address']}: RDS must remain private")
    print(json.dumps({'expected_account_id': expected, 'changes': dict(summary),
                      'errors': failures, 'applied': False}, ensure_ascii=False, indent=2))
    return 1 if failures else 0


if __name__ == '__main__':
    raise SystemExit(main())
