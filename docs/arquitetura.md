# Arquitetura do MVP

```mermaid
flowchart TD
  S3[State S3 protegido] --> N[shared-network: uma VPC / duas AZs]
  N --> D[develop: ALB HTTPS + ECS privado + RDS privado]
  N --> P[production: WAF + ALB HTTPS + ECS privado + RDS privado]
  N --> E[Endpoints compartilhados: ECR / Logs / Secrets / S3]
```

A rede tem state próprio. Cada ambiente mantém seus próprios security groups, banco, segredos,
ECR, serviço e load balancer. A API recebe 8080 somente do seu ALB; cada banco recebe 5432 somente
do SG de aplicação do mesmo ambiente. A role da API não tem permissões AWS. A execution role
recebe somente o segredo app; a tarefa operacional separada pode receber o owner gerenciado pelo RDS.

Subnets app/banco privadas, sem NAT; quatro endpoints de interface em uma AZ no MVP e um gateway
S3 atendem ambos os ambientes. Não há saída geral à internet. Dependências externas em runtime
exigem rever a conectividade. `endpoint_az_count=2` adiciona redundância dos endpoints.

MVP: uma tarefa, PostgreSQL 17 Single-AZ, backups de 7 dias e proteção contra exclusão. Não há HA.
O modo `ha` exige múltiplas tarefas, Multi-AZ e operação reforçada. O SQL atual de schema/demo
continua no startup por escolha do projeto; uma tarefa privada faz somente bootstrap da role app.

Imagens amd64 por digest, execução sem root com filesystem somente leitura e volume `/app/tmp`,
health checks de readiness, circuit breaker e TLS `verify-full` no banco. Produção adiciona WAF
com limite por IP/tamanho de corpo. API pública sem autenticação, conforme autorização.
Logs têm retenção; alarmes existem mesmo com SNS desativado. Sem email confirmado não há alerta
externo. State/plan continuam sensíveis; S3 usa criptografia, versionamento, bloqueio público e locking.

Terraform 1.17.1/provider AWS 6.25.0. O fluxo anterior de develop foi testado na AWS; a arquitetura
compartilhada foi validada com provider simulado e deverá passar pelo primeiro apply/aceite real.

No modo startup, o rollout para a tarefa antiga antes de iniciar a nova (mínimo saudável 0%,
máximo 100%), evitando startups simultâneos e aceitando uma breve indisponibilidade no MVP.
