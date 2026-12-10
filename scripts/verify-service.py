#!/usr/bin/env python3
import json, subprocess, sys, time, urllib.error, urllib.request
folder=sys.argv[1]
outputs=json.loads(subprocess.check_output(['terraform',f'-chdir={folder}','output','-json'],text=True))
def output(key):
 value=outputs[key]['value']
 if not isinstance(value,str) or not value:
  raise SystemExit(f'Missing application output: {key}')
 return value
expected=output('task_definition')
subprocess.run(['aws','ecs','wait','services-stable','--cluster',output('cluster'),'--services',output('service')],check=True)
deadline=time.monotonic()+240
while True:
 response=json.loads(subprocess.check_output(['aws','ecs','describe-services','--cluster',output('cluster'),'--services',output('service'),'--output','json'],text=True))
 if response.get('failures') or len(response.get('services',[])) != 1:
  raise SystemExit('Expected ECS service was not found')
 service=response['services'][0]
 if service['taskDefinition'] != expected:
  raise SystemExit('Deployment rolled back; reconcile Terraform to the previous approved digest.')
 primary=next((d for d in service['deployments'] if d.get('status')=='PRIMARY' and d['taskDefinition']==expected),None)
 if primary and primary.get('rolloutState')=='FAILED':
  raise SystemExit('Expected ECS deployment failed')
 if primary and primary.get('rolloutState')=='COMPLETED' and service['runningCount'] >= 1 and service['pendingCount']==0:
  break
 if time.monotonic() >= deadline:
  raise SystemExit('Expected ECS deployment did not complete within four minutes after services-stable')
 time.sleep(5)
url=output('api_url')
deadline=time.monotonic()+240
while True:
 try:
  with urllib.request.urlopen(url+'/actuator/health/readiness',timeout=20) as response:
   if response.status == 200 and json.load(response) == {'status':'UP'}:
    break
 except (urllib.error.URLError, TimeoutError, ValueError):
  pass
 if time.monotonic() >= deadline:
  raise SystemExit('HTTPS readiness did not become healthy within four minutes')
 time.sleep(5)
print('Expected task definition is healthy; HTTPS readiness succeeded.')
