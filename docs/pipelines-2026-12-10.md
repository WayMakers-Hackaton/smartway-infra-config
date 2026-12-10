# Pipelines — 10/12/2026

## Código publicado

- Backend: `feat/backend-runtime-security`, commit `d28a4637a3d0529542fe00cdb54ccedfb48e7bd3`.
- Infraestrutura: `main`, implementação da action no commit `6125ca500fa8299d14ccb88e6628ecaba11ffe53`.
- Não foi feito merge da feature. O gatilho automático de develop passa a valer quando a feature for integrada em `develop`.
- Produção continua manual pelo roteiro operacional. As Actions de produção ainda precisam de uma role e de variáveis próprias antes de serem usadas; a role desta etapa atende somente develop.

## Validação concluída

- [Infra CI: seis jobs aprovados](https://github.com/WayMakers-Hackaton/smartway-infra-config/actions/runs/48600257667): scripts e os cinco roots Terraform, incluindo testes dos ambientes.
- [Backend: Maven verify e build/scan aprovados](https://github.com/WayMakers-Hackaton/smartway-backend/actions/runs/48600413951), no commit final da feature. O job de deploy desta execução ainda não começou.
- Seis testes locais do guard de rollout aprovados, incluindo a rejeição de alterações de banco, roles, comandos, produção e desativação da retenção das revisões.
- OIDC do backend autenticou e publicou imagens no ECR nas tentativas anteriores. O plano chegou a ser aprovado pelo guard, sem alterações de banco/rede/IAM da aplicação.
- A role recebeu somente leituras adicionais necessárias ao refresh: `GetResourcePolicy` do segredo de develop e `DescribeTaskDefinition` na região.
- A tentativa de desativar a revisão antiga foi negada pela AWS. A solução aplicada preserva as revisões: `skip_destroy=true` e `create_before_destroy`. A role não possui `DeregisterTaskDefinition`.
- A configuração de retenção foi aplicada em develop como alteração de metadados: zero recursos criados, um alterado e zero destruídos. A API permanece na revisão 4 enquanto a pipeline aguarda.
- Produção foi conferida por leitura: revisão `smartway-production-api:2`, uma tarefa saudável, readiness/liveness UP, duas rotas e JSON UTF-8 com “Praça Central”. Nenhum deploy de produção foi executado nesta etapa.

## Pendência observada às 17:17 UTC

O [job Deploy develop](https://github.com/WayMakers-Hackaton/smartway-backend/actions/runs/48600413951/job/149346250111)
está em `waiting`, sem executor. O Environment permite `develop` e a branch exata da feature,
não tem reviewers nem temporizador configurados. A API retorna `current_user_can_approve=false`.
A mesma regra de branch foi revalidada sem alteração das permissões.

O cancelamento normal foi aceito, mas não encerrou o estado de espera. O cancelamento forçado
respondeu HTTP 409, indicando que a execução não estava em andamento; a reexecução do job
respondeu HTTP 403, indicando que a execução ainda estava em andamento. Não houve apply nessa
execução. É necessário resolver esse estado do GitHub e reexecutar o job para validar o deploy
completo antes de considerar o CD aprovado.

A criação do PR rascunho também retornou HTTP 500 no GitHub por REST e erro interno no GraphQL.
Nenhum PR foi criado nas verificações realizadas. A branch e todos os commits estão publicados.

O navegador disponível para o agente não está autenticado no repositório privado. Foi solicitada
a mensagem exibida na página autenticada do usuário para esclarecer a retenção do Environment.

## Após liberar o job

1. Confirmar o término do cancelamento solicitado e reexecutar o job, ou iniciar uma nova execução manual com `deploy_develop=true` quando a fila permitir.
2. Acompanhar o apply, o rollout ECS e os checks HTTPS até sucesso.
3. Conferir a imagem por digest e sincronizar `image_digest` no tfvars local de develop. O digest local atual não foi trocado por uma imagem ainda não implantada.
4. Registrar o resultado efetivo aqui e criar o PR da feature para `develop` quando o GitHub voltar a aceitar sua criação.

O fluxo e os limites de acesso estão descritos em [pipelines.md](pipelines.md).
