import json
from pathlib import Path
import runpy
import sys
import unittest
from unittest.mock import patch

main = runpy.run_path(str(Path(__file__).parents[1] / 'scripts/review-ci-rollout.py'))['main']


def fixture():
    digest = 'sha256:' + 'b' * 64
    container = {'name': 'api', 'image': 'repository@sha256:' + 'a' * 64,
                 'environment': [{'name': 'SPRING_PROFILES_ACTIVE', 'value': 'cloud'}],
                 'readonlyRootFilesystem': True}
    before = {'execution_role_arn': 'api-execution', 'task_role_arn': 'application',
              'skip_destroy': True,
              'container_definitions': json.dumps([container])}
    container['image'] = 'repository@' + digest
    after = {**before, 'container_definitions': json.dumps([container])}
    return {'variables': {key: {'value': value} for key, value in {
        'environment': 'develop', 'start_service': True, 'enable_application': True,
        'database_initialization': 'startup', 'desired_count': 1, 'max_count': 1,
        'image_digest': digest}.items()}, 'resource_changes': [{
            'address': 'module.application[0].aws_ecs_task_definition.api',
            'type': 'aws_ecs_task_definition', 'mode': 'managed',
            'change': {'actions': ['delete', 'create'], 'before': before, 'after': after}}]}


class RolloutReview(unittest.TestCase):
    def check_document(self, document, environment=None):
        argv = ['review', 'directory', 'plan']
        if environment:
            argv += ['--environment', environment]
        with patch.object(sys, 'argv', argv), patch('subprocess.check_output', return_value=json.dumps(document)):
            main()

    def test_accepts_only_image_update(self):
        self.check_document(fixture())

    def test_rejects_production(self):
        document = fixture()
        document['variables']['environment']['value'] = 'production'
        with self.assertRaises(SystemExit): self.check_document(document)

    def test_accepts_explicit_production_image_rollout(self):
        document = fixture()
        document['variables']['environment']['value'] = 'production'
        self.check_document(document, 'production')

    def test_production_rejects_develop_state(self):
        with self.assertRaises(SystemExit): self.check_document(fixture(), 'production')

    def test_production_rejects_database_change(self):
        document = fixture()
        document['variables']['environment']['value'] = 'production'
        document['resource_changes'].append({'address': 'module.database.aws_db_instance.this', 'type': 'aws_db_instance', 'change': {'actions': ['update']}})
        with self.assertRaises(SystemExit): self.check_document(document, 'production')

    def test_rejects_task_family_change(self):
        document = fixture()
        document['resource_changes'][0]['change']['after']['family'] = 'other-application'
        with self.assertRaises(SystemExit): self.check_document(document)

    def test_accepts_provider_defaults_during_production_task_replacement(self):
        document = fixture()
        document['variables']['environment']['value'] = 'production'
        change = document['resource_changes'][0]['change']
        change['before'].update(ipc_mode='', pid_mode='', tags={}, enable_fault_injection=False)
        change['after'].update(ipc_mode=None, pid_mode=None, tags=None, enable_fault_injection=None)
        change['after_unknown'] = {'enable_fault_injection': True}
        self.check_document(document, 'production')

    def test_rejects_explicitly_enabling_fault_injection(self):
        document = fixture()
        change = document['resource_changes'][0]['change']
        change['before']['enable_fault_injection'] = False
        change['after']['enable_fault_injection'] = True
        with self.assertRaises(SystemExit): self.check_document(document)

    def test_rejects_circuit_breaker_change_in_production(self):
        document = fixture()
        document['variables']['environment']['value'] = 'production'
        document['resource_changes'] = [{
            'address': 'module.application[0].aws_ecs_service.this',
            'type': 'aws_ecs_service', 'mode': 'managed',
            'change': {'actions': ['update'],
                       'before': {'task_definition': 'previous', 'deployment_circuit_breaker': [{'enable': True, 'rollback': True}]},
                       'after': {'task_definition': None, 'deployment_circuit_breaker': [{'enable': False, 'rollback': False}]}}}]
        with self.assertRaises(SystemExit): self.check_document(document, 'production')

    def test_accepts_only_service_revision_change_in_production(self):
        document = fixture()
        document['variables']['environment']['value'] = 'production'
        document['resource_changes'] = [{
            'address': 'module.application[0].aws_ecs_service.this',
            'type': 'aws_ecs_service', 'mode': 'managed',
            'change': {'actions': ['update'],
                       'before': {'task_definition': 'previous', 'desired_count': 1},
                       'after': {'task_definition': None, 'desired_count': 1}}}]
        self.check_document(document, 'production')

    def test_rejects_database_change(self):
        document = fixture()
        document['resource_changes'].append({'address': 'module.database.aws_db_instance.this', 'type': 'aws_db_instance', 'change': {'actions': ['update']}})
        with self.assertRaises(SystemExit): self.check_document(document)

    def test_rejects_role_change(self):
        document = fixture()
        document['resource_changes'][0]['change']['after']['execution_role_arn'] = 'owner-execution'
        with self.assertRaises(SystemExit): self.check_document(document)

    def test_rejects_command_override(self):
        document = fixture()
        after = document['resource_changes'][0]['change']['after']
        container = json.loads(after['container_definitions'])[0]
        container['command'] = ['unexpected-command']
        after['container_definitions'] = json.dumps([container])
        with self.assertRaises(SystemExit): self.check_document(document)

    def test_rejects_disabling_revision_retention(self):
        document = fixture()
        document['resource_changes'][0]['change']['after']['skip_destroy'] = False
        with self.assertRaises(SystemExit): self.check_document(document)

    def test_recovers_retained_deposed_revision(self):
        document = fixture()
        resource = document['resource_changes'][0]
        resource['deposed'] = 'previous-revision'
        resource['change']['actions'] = ['delete']
        resource['change']['after'] = None
        self.check_document(document)

    def test_rejects_deleting_current_revision(self):
        document = fixture()
        resource = document['resource_changes'][0]
        resource['change']['actions'] = ['delete']
        resource['change']['after'] = None
        with self.assertRaises(SystemExit): self.check_document(document)

    def test_rejects_deregistering_deposed_revision(self):
        document = fixture()
        resource = document['resource_changes'][0]
        resource['deposed'] = 'previous-revision'
        resource['change'].update(actions=['delete'], after=None)
        resource['change']['before']['skip_destroy'] = False
        with self.assertRaises(SystemExit): self.check_document(document)


if __name__ == '__main__':
    unittest.main()
