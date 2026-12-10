# Operação, backup e rollback

## Saúde e observabilidade

Contrato preparado: readiness em /actuator/health/readiness, incluindo conectividade do banco;
precisa ser implementado/conferido no backend real. ALB e ECS têm grace period e health checks.
Circuit breaker pode recuperar uma versão anterior saudável; primeiro deploy não tem versão para
recuperar. verify-service.py exige a task definition esperada para não considerar rollback como
sucesso da versão nova. Terraform continua dono do digest; após rollback, reconciliar a configuração
persistida antes do próximo apply.

Logs com retenção configurada (30 dias default), métricas/Container Insights, alarmes de zero
healthy targets, 5xx ALB/API, CPU/memória e espaço RDS. SNS email exige confirmação e teste real;
sem destinatário não há entrega externa. Ative a tag SmartWayEnvironment para alocação de custos usada
pelo budget. Alertas de orçamento podem atrasar e não interrompem gastos. Não registrar senhas,
corpos sensíveis, perfis ou parâmetros SQL. Nenhum alerta/email foi enviado nesta execução.

## Migrações e rollback

A imagem/comando da migração são fornecidos pelo backend; esta infra apenas executa a tarefa
privada e verifica exit code. O serviço não deve usar owner nem migrar automaticamente em cloud.
Migrações devem preservar compatibilidade durante rollout (expand/contract). DDL destrutivo não
tem rollback automático: exige backup, janela e procedimento de recuperação aprovado.

Para rollback de código: recuperar digest aprovado anterior, atualizar os inputs persistidos do
ambiente, gerar/revisar novo plano, aplicar e conferir readiness/task definition. Não trocar só
a task definition no ECS fora do Terraform. Uma migração aditiva pode permanecer ao voltar código.

## Banco e restauração

RDS criptografado, backups automáticos configuráveis, snapshot final por padrão e proteção de
exclusão; produção usa Multi-AZ. Multi-AZ não substitui backup. Develop Single-AZ não é HA.

Antes de alteração arriscada, criar snapshot manual e aguardar available. Para restaurar, usar
snapshot/point-in-time para uma **nova instância privada**, mantendo a original; conferir SG,
criptografia, credenciais, schema/histórico de migrações e dados por uma tarefa privada de manutenção.
Reconciliar senhas do snapshot com Secrets Manager atual e importar/gerenciar a instância nova no
Terraform com plano revisado. Trocar endpoint via rollout, testar e somente então decidir sobre a
instância antiga. Não abrir RDS à internet para operar. RPO/RTO e restauração/failover não foram testados.

Backup local: `docker compose exec -T db pg_dump -U smartway -d smartway > backup.sql`.
Proteger fora do Git; restaurar com psql -v ON_ERROR_STOP=1 em banco novo. Reset apaga todo o volume.

## Segredos e estado

Owner gerenciado pelo RDS; senha app gerada fora do Terraform. O script de inicialização recusa
sobrescrever versões existentes. Rotação exige coordenar mudança da role e reinício das tarefas
para reinjetar o secret; uma role única pode causar interrupções. Alternância de roles e rotação
sem downtime não estão implementadas. A criação/privilégios do usuário dependem da tarefa real
entregue pelo backend e devem ser verificados antes de ativar o serviço.

States/plans são sensíveis. Restrinja S3, proteja backups locais e não faça force-unlock sem
conferir execuções ativas. Restaurar state antigo exige reconciliar recursos reais. Planos expiram
após 7 dias e podem ficar obsoletos antes; gere outro plano se estado/configuração mudarem.
Fonte RDS: https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_CommonTasks.BackupRestore.html
