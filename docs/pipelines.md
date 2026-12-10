# Pipelines SmartWay

Estado da implantação e evidências: [validação de 10/12/2026](pipelines-2026-12-10.md).

## Backend

A CI valida `main`, `develop`, branches `feat/**`, PRs para develop/main e execução manual.
Ela executa Maven verify, build Linux amd64 e scan com bloqueio de HIGH/CRITICAL.

O deploy de develop é acrescentado ao workflow do backend:

- Push em `develop`: CI e deploy de develop após sucesso dos testes e scan.
- Execução manual com `deploy_develop=true`: permite testar o deploy a partir de develop ou da
  branch de implantação `feat/backend-runtime-security`, autorizada no Environment develop.
- Push em feature ou main: CI; não publica automaticamente em produção.

O job de build não tem permissão OIDC/AWS. A imagem escaneada é salva como artefato privado,
com checksum e retenção de um dia. O job de deploy verifica o checksum, carrega a mesma imagem
e obtém credenciais AWS temporárias por OIDC. Não há chave AWS permanente na pipeline.

## Action privada de infraestrutura

`.github/actions/deploy-develop/action.yml` é consumida pelo backend usando um commit exato da
infraestrutura. O compartilhamento de actions privadas está limitado à organização. A action
valida o repositório chamador e as branches permitidas; a role AWS também valida o subject OIDC
do backend e seu Environment develop. Nenhum token pessoal foi copiado para Actions.

Deploy keys estão desabilitadas por política no repositório. A integração usa o mecanismo nativo
de compartilhamento de actions privadas do GitHub, sem alterar essa política.

Environment `develop` no backend:

| Variável | Conteúdo |
| --- | --- |
| AWS_REGION | us-east-1 |
| STATE_BUCKET | Bucket SmartWay existente |
| AWS_INFRA_ROLE_ARN | Role smartway-develop-ci-deploy |
| TFVARS_JSON | Inputs atuais de develop, sem senhas |

O digest da API é substituído pelo digest recém-publicado antes de planejar. O bootstrap do banco
e seu digest permanecem preservados. Alterações de banco, credenciais, rede ou parâmetros de tarefa
exigem operação separada; não são liberadas pelo guard `scripts/review-ci-rollout.py`.

## IAM e state

O root `bootstrap/ci-develop` gerencia somente a role OIDC e sua policy, em state separado
`ci-develop/terraform.tfstate`. Ele é aplicado pelo operador local, não pela própria role de CI.

O subject confirmado pela API GitHub usa IDs imutáveis:

```text
repo:WayMakers-Hackaton@366505845/smartway-backend@1488896852:environment:develop
```

As gravações da role ficam restritas ao ECR develop, state/plans de develop, registro da task
definition da API e atualização do seu serviço ECS. PassRole inclui somente as roles existentes
da API. A role não pode editar IAM, modificar bancos/rede, ler valores de segredos ou escrever
no state/serviço de produção. Leituras de inventário necessárias ao refresh ficam em us-east-1.

O plano binário e seu texto são preservados no S3 privado antes do apply. O guard libera somente
a troca da imagem da API e a revisão do serviço, preservando parâmetros do container e IAM.
O mesmo plano revisado é aplicado; readiness, versão e rotas são conferidos por HTTPS.

A task definition da API usa `skip_destroy=true` e `create_before_destroy`: o rollout registra
a nova revisão e preserva as anteriores para rollback. A CI não recebe `DeregisterTaskDefinition`,
que exige `Resource: *`. `DescribeTaskDefinition` também exige `Resource: *` e fica limitado
à região, conforme a [referência IAM do ECS](https://docs.aws.amazon.com/service-authorization/latest/reference/list_ecs.html).
Os planos rejeitados também ficam no S3 privado para diagnóstico, sem aplicação.

Se um apply parcial deixar uma revisão anterior como `deposed`, o guard permite concluir
somente a remoção desse registro do state quando `skip_destroy=true`. A revisão segue
disponível no ECS; a remoção da revisão atual ou a desativação de revisões continua bloqueada.

## Produção e operação

O deploy automático de produção é configurado no backend para pushes em `main`, inclusive
merges, após testes e scan. Ele usa uma role OIDC própria e o Environment `production`
restrito a `main`, sem aprovação manual por execução. O fluxo completo, limites de acesso
e integração estão em [deploy automático de produção](production-ci.md).

A role develop continua sem acesso de deploy a produção. Os workflows manuais
`plan.yml`/`apply.yml` da infraestrutura são ferramentas separadas para mudanças operacionais;
a nova role de CI permite somente rollout da imagem e não autoriza mudanças de fundação.

Após um deploy pela CI, sincronizar o digest dos inputs locais antes de executar um novo apply
local, para não selecionar acidentalmente a imagem anterior. Para atualizar a action compartilhada,
validar e commitar a infraestrutura e atualizar o commit fixado no workflow do backend.
