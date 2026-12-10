#!/usr/bin/env python3
import json, subprocess, sys, urllib.request
folder=sys.argv[1]
def output(key):
 return subprocess.check_output(['terraform',f'-chdir={folder}','output','-raw',key],text=True).strip()
expected=output('task_definition')
response=json.loads(subprocess.check_output(['aws','ecs','describe-services','--cluster',output('cluster'),'--services',output('service')],text=True))
service=response['services'][0]
if service['taskDefinition'] != expected or any(d.get('rolloutState')!='COMPLETED' for d in service['deployments']):
 raise SystemExit('Deployment rolled back or did not complete; reconcile Terraform to previous approved digest.')
if service['runningCount'] < 1:
 raise SystemExit('No running API tasks')
url=output('api_url')
with urllib.request.urlopen(url+'/actuator/health/readiness',timeout=20) as response:
 if response.status != 200: raise SystemExit('Readiness failed')
print('Expected task definition is healthy; HTTPS readiness succeeded.')
