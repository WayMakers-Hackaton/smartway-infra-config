"""Production deploys must fail closed before reaching AWS for other callers/events."""
import os
from pathlib import Path
import subprocess
import unittest


class ProductionEntrypoint(unittest.TestCase):
    def test_rejects_unauthorized_callers_before_any_deployment(self):
        allowed = {
            'GITHUB_REPOSITORY': 'WayMakers-Hackaton/smartway-backend',
            'GITHUB_REF': 'refs/heads/main', 'GITHUB_EVENT_NAME': 'push',
            'INFRA_COMMIT': 'a' * 40, 'AWS_REGION': 'us-east-1',
            'STATE_BUCKET': 'smartway-tfstate-794196173640-us-east-1',
        }
        rejected = [
            {'GITHUB_REPOSITORY': 'someone/another-repository'},
            {'GITHUB_REF': 'refs/heads/develop'},
            {'GITHUB_REF': 'refs/heads/feat/production-auto-deploy'},
            {'GITHUB_EVENT_NAME': 'pull_request'},
            {'GITHUB_EVENT_NAME': 'workflow_dispatch'},
            {'AWS_REGION': 'us-west-2'},
            {'STATE_BUCKET': 'another-state-bucket'},
            {'INFRA_COMMIT': 'main'},
        ]
        script = Path(__file__).resolve().parents[1] / 'scripts/ci-production-deploy.sh'
        for overrides in rejected:
            with self.subTest(overrides=overrides):
                result = subprocess.run(['bash', str(script)], env={**os.environ, **allowed, **overrides}, capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout, '')
                self.assertEqual(result.stderr, '')
