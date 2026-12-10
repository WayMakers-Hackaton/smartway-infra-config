# Operação, backup e rollback

Use `verify-foundation.py`, `verify-service.py` e `smoke-api.py` conforme o roteiro de retomada.
Readiness inclui banco; a verificação do serviço exige a task definition esperada para não tratar
um rollback automático como sucesso da versão nova. Logs têm retenção; alarmes CloudWatch sem
SNS não enviam notificações externas. Não registrar senhas/corpos sensíveis nos logs.

Para rollback, selecionar o digest aprovado anterior nos inputs persistidos, revisar/aplicar novo
plano e conferir readiness/versão. Terraform é dono da task definition. SQL roda no startup no MVP;
a reversão da imagem não desfaz alterações de banco. Circuit breaker também não desfaz DDL.

RDS privado/criptografado, backup automático de 7 dias, snapshot final e proteção de exclusão.
Single-AZ no MVP não oferece HA. Snapshot/PITR devem restaurar uma instância privada separada;
conferir credenciais, SGs, dados e compatibilidade, ajustar o endpoint e testar antes da troca.
Restauração, RPO/RTO e failover ainda não foram ensaiados. Não abrir o banco à internet para operar.

O owner é gerenciado pelo RDS. O segredo app é inicializado fora do Terraform e seu helper recusa
sobrescrever versões. Rotação exige atualizar role e reiniciar tarefas de forma coordenada.
`prepare-app-secret.py` restaura/importa segredo do ambiente após teardown sem ler/resetar sua senha.

## Encerramento

Primeiro parar o serviço (`start_service=false`), revisar/aplicar; depois remover proteção de
exclusão temporariamente e gerar plano de destroy. Conferir snapshot final com nome único e
`skip_final_snapshot=false`. ECR não vazio exige liberação explícita de `force_delete_images=true`.
Destruir ambientes antes da rede compartilhada; preservar bootstrap/S3, zona e certificado comuns.
Se retirar toda a stack, snapshots e S3 continuam podendo gerar cobrança. Nunca executar destroy
de outro projeto ou apagar segredo pendente para contornar uma colisão de nome.

States/plans contêm dados sensíveis. Restrinja o bucket e proteja backups locais. Não usar
force-unlock sem conferir operações ativas. Planos antigos não servem depois do teardown.
Em 10/12 a VPC existente foi adotada no state compartilhado, sem teardown. A rede não pertence
mais ao state develop. Usar os roots atuais e destruir os ambientes antes da rede somente quando
houver solicitação explícita de encerramento; os ambientes ativos devem permanecer funcionando.
