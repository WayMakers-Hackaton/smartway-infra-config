# Arquitetura da infraestrutura

Escopo: somente infraestrutura. A documentação do produto permanece em `../documentacao` no
workspace pai; suas propostas funcionais não foram implementadas nem fechadas neste repositório.
Backend e frontend continuam sob responsabilidade de seus próprios repositórios/equipes.

Módulos Terraform pequenos: network, registry, database, application, operations e ci. Roots
independentes para bootstrap, develop e production; estado remoto S3 criptografado, versionado,
sem acesso público, TLS obrigatório e locking nativo `use_lockfile` do Terraform 1.17.1.

VPC em duas AZs; ALB público somente HTTPS; app e banco em subnets privadas. Backend recebe
8080 apenas do SG do ALB; RDS recebe 5432 apenas do SG de app, também usado pela tarefa privada
de migração. RDS não é público. Endpoints de interface ECR API, ECR DKR, Logs e Secrets Manager
nas duas AZs, mais gateway S3; não há NAT nem saída geral à internet. Dependências externas em
runtime precisam de revisão de conectividade. Custos e comparação com NAT em custos.md.

Ambiente develop previsto: 1 tarefa e RDS Single-AZ, sem alegação de alta disponibilidade.
Produção exige 2+ tarefas, RDS Multi-AZ, backups e proteção de exclusão. A fundação pode ser
preparada sem iniciar tarefas; isso não elimina seus custos recorrentes.

ECR com tags imutáveis e expiração de imagens sem tag. Serviço Fargate com health checks,
grace period, circuit breaker e autoscaling. Terraform controla task definitions e digest da
imagem; somente desired_count é ignorado, por pertencer ao autoscaling. Migrações executadas
antes do rollout usam tarefas privadas e credencial distinta; sua implementação é dependência
do backend. Não há rollback automático de DDL destrutivo.

Roles de aplicação, execução e CI distintas. A aplicação não tem permissões AWS. A execução da
API acessa apenas ECR/logs/segredo app; a execução de migração também pode obter segredo owner.
Senha owner gerenciada pelo RDS; valor do segredo app inicializado fora do Terraform. State e
plans continuam sensíveis, mesmo sem senhas explícitas em tfvars.

Logs com retenção, alarmes de destinos saudáveis, 5xx, CPU/memória e espaço RDS; SNS configurável;
Budget com limite fornecido pelo operador. Orçamento alerta, não interrompe gastos. DNS/ACM opcionais
até haver domínio; não existe fallback de produção com HTTP público.

Versões preservadas: Terraform 1.17.1 / provider AWS 6.25.0 e PostgreSQL local 17.7-alpine por digest.
Compatibilidade com o backend real, imagem, certificados, quotas e permissões só poderá ser testada
quando os respectivos artefatos e a conta estiverem disponíveis.
