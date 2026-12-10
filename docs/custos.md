# Custos e capacidade do MVP

A fundação cobra mesmo com o serviço parado. Para comparar custos, considerar 730 horas/mês como
premissa, tráfego, região `us-east-1`, impostos e armazenamento. Não há estimativa mensal fechada
sem carga e orçamento definidos pelo responsável.

| Item | Configuração inicial |
| --- | --- |
| Rede | Uma VPC compartilhada, sem NAT; 4 endpoints de interface em 1 AZ e gateway S3 |
| Cada ambiente | 1 ALB, 1 tarefa Fargate 0.5 vCPU/1 GiB e 1 PostgreSQL t4g.micro Single-AZ |
| Banco | 20 GiB gp3, expansão até 100, backups de 7 dias e snapshot final |
| Produção | WAF regional opcional; desativado temporariamente nesta conta por autorização do usuário |
| Outros | IPv4 público do ALB, ECR, Secrets Manager, logs/Insights/alarmes, DNS e requests S3 |

Compartilhar endpoints evita duplicá-los em cada ambiente; mantê-los em uma AZ reduz associações
pagas, com dependência dessa AZ. Na adoção da VPC existente em 10/12 foram preservados os endpoints
nas duas AZs: a conta atual tem oito associações de interface, em vez das quatro da configuração
inicial da tabela. O modo HA exige rever também tarefas, banco e custos.
Orçamento e email continuam pendentes; `enable_budget=false` e `enable_notifications=false` no
MVP. Budget alerta, não interrompe recursos. SNS exige permissão e confirmação do destinatário.

Após destroy, permanecem o bucket versionado de state e o snapshot final, que podem gerar custo.
Zona/certificado compartilhados não são removidos. Estimativas históricas do teste anterior estão
em `teste-aws-2026-12-09.md` e não representam o novo desenho de rede compartilhada.
