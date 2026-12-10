# Custos e capacidade

Sem região, orçamento e carga fornecidos não há estimativa monetária nesta entrega.
Data de consulta das fontes: 08/12/2026 (America/Sao_Paulo). A fundação já tem componentes pagos,
mesmo com `enable_application=false` ou `start_service=false`.

| Componente | Premissas para calcular na região escolhida |
| --- | --- |
| Fargate | Linux x86_64, 0.5 vCPU e 1 GiB por tarefa default; 1 em develop, 2+ em production; somar tarefas temporárias de deploy/migração e autoscaling |
| RDS | PostgreSQL major 17, db.t4g.micro de exemplo, 20 GiB gp3 expansível até 100; Single-AZ vs Multi-AZ; créditos CPU e backups além da franquia |
| ALB | horas provisionadas, LCUs, tráfego e IPv4 públicos cobrados conforme uso |
| PrivateLink | 4 serviços × 2 AZs = 8 associações endpoint/AZ por ambiente, horas e GB processados |
| S3 | state/versionamento, lockfiles/requests, planos por 7 dias; gateway S3 não tem a mesma tarifa horária de interface endpoint |
| ECR | GB armazenados, scans e transferência conforme modalidade; imagens tagged de commits ficam retidas para rastreio/rollback |
| Secrets Manager | 2 segredos por ambiente (owner RDS e app), chamadas e rotação |
| CloudWatch/SNS | logs/ingestão/retention, Container Insights, alarmes e notificações |
| Route 53/ACM | hosted zone, consultas, domínio/renovação e tipo de certificado escolhido; não assumir custo zero sem conferir modalidade |
| CI de infraestrutura | minutos de runners e armazenamento; builds do backend/frontend pertencem aos outros repositórios |

Foi escolhido endpoint privado em duas AZs para evitar saída geral à internet e dependência de NAT.
Não foi afirmado ser a opção mais barata. Compare o custo das 8 associações/AZ com 1 NAT em develop
(mais barato em algumas cargas, ponto de falha e possível tráfego entre AZs) e 2 NAT em produção
(custo por hora e GB). NAT não foi provisionado. Adicionar serviços externos exige redesenhar a saída.

No [AWS Pricing Calculator](https://calculator.aws/), crie estimativas separadas por ambiente e região.
Use 730h/mês **apenas como premissa de comparação**, e inclua tráfego, retenção, tasks de pico,
backups manuais, armazenamento de snapshots após exclusão e recursos duplicados durante restauração.
Salve a estimativa com data, região, moeda, impostos/câmbio e premissas. Não use free tier como garantia.
Fontes: [PrivateLink](https://aws.amazon.com/privatelink/pricing/),
[Fargate](https://aws.amazon.com/fargate/pricing/), [RDS PostgreSQL](https://aws.amazon.com/rds/postgresql/pricing/),
[ALB](https://aws.amazon.com/elasticloadbalancing/pricing/), [CloudWatch](https://aws.amazon.com/cloudwatch/pricing/).

Quando enable_budget=true, budget_usd deve ser positivo. Production exige orçamento; develop
permite enable_budget=false no teste temporário. Alertas 80/100% se email for fornecido; ativar a tag SmartWayEnvironment
para filtro de custos e confirmar assinaturas SNS. Alertas não param tarefas, bancos ou gastos e podem
chegar depois da cobrança. Reduzir desired count a zero não elimina RDS, ALB, endpoints ou snapshots.
Não execute destroy para economizar sem revisar proteção, snapshots e preservação dos dados.

O teste até 11/12/2026 tem estimativa com preços consultados e premissas em teste-aws-2026-12-09.md.
