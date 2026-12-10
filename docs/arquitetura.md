# Arquitetura do MVP

```mermaid
flowchart TD
  S3[State S3 protegido] --> N[shared-network: uma VPC / duas AZs]
  N --> D[develop: ALB HTTPS + ECS privado + RDS privado]
  N --> P[production: ALB HTTPS + ECS privado + RDS privado]
  P -. habilitar após liberação IAM .-> W[WAF opcional: desativado no MVP atual]
  N --> E[Endpoints compartilhados: ECR / Logs / Secrets / S3]
```

A rede tem state próprio. Cada ambiente mantém seus próprios security groups, banco, segredos,
ECR, serviço e load balancer. A API recebe 8080 somente do seu ALB; cada banco recebe 5432 somente
do SG de aplicação do mesmo ambiente. A role da API não tem permissões AWS. A execution role
recebe somente o segredo app; a tarefa operacional separada pode receber o owner gerenciado pelo RDS.

Subnets app/banco privadas, sem NAT; quatro endpoints de interface e um gateway S3 atendem ambos
os ambientes. A conta atual preserva endpoints em duas AZs (`endpoint_az_count=2`); o padrão de
uma implantação nova é uma AZ. Não há saída geral à internet. Dependências externas em runtime
exigem rever a conectividade.

A VPC existente `vpc-0d8382d332b45baa2` foi adotada no state `shared-network` em 10/12, sem
recriação. Seu prefixo físico `smartway-develop` foi mantido (`network_name`) para preservar o
security group dos endpoints. Os 22 recursos de rede passaram para o state compartilhado e os
11 recursos de segurança exclusivos de develop passaram de `module.network` para `module.security`.
O banco e os dados de develop foram preservados; produção usa outro banco/segredo na mesma VPC.

MVP: uma tarefa, PostgreSQL 17 Single-AZ, backups de 7 dias e proteção contra exclusão. Não há HA.
O modo `ha` exige múltiplas tarefas, Multi-AZ e operação reforçada. O SQL atual de schema/demo
continua no startup por escolha do projeto; uma tarefa privada faz somente bootstrap da role app.

Imagens amd64 por digest, execução sem root com filesystem somente leitura e volume `/app/tmp`,
health checks de readiness, circuit breaker e TLS `verify-full` no banco. O código permite WAF
com limite por IP/tamanho de corpo. Na conta atual ele está desativado temporariamente por escolha
explícita do usuário em 10/12, após a AWS negar `wafv2:CreateWebACL`; os inputs de produção usam
`enable_waf=false`. API pública sem autenticação, conforme autorização.
Logs têm retenção; alarmes existem mesmo com SNS desativado. Sem email confirmado não há alerta
externo. State/plan continuam sensíveis; S3 usa criptografia, versionamento, bloqueio público e locking.

Terraform 1.17.1/provider AWS 6.25.0. Testes com AWS simulado verificam o contrato local; o aceite
real de cada implantação exige os verificadores de fundação, serviço e API.

No modo startup, o rollout para a tarefa antiga antes de iniciar a nova (mínimo saudável 0%,
máximo 100%), evitando startups simultâneos e aceitando uma breve indisponibilidade no MVP.
O rebalanceamento automático entre AZs fica desativado nesse modo, pois o ECS não o aceita
com `maximumPercent=100`. O modo de migração permite habilitá-lo com rollout de até 200%.
