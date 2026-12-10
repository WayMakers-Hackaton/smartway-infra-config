# Pipelines validadas — 10/12/2026

O CI e o deploy completo de develop foram executados com sucesso. Produção permanece com operação manual pelo roteiro operacional.

## Código publicado

- Backend: `feat/backend-runtime-security`, commit `57837249e1660e02629edcb350512ea5ad3bba5d`, no [PR rascunho #10](https://github.com/WayMakers-Hackaton/smartway-backend/pull/10), com destino a `develop`.
- Infraestrutura: commits publicados diretamente em `main`, conforme autorizado.
- Action de deploy fixada no commit `19a2aa43a546b867bf277924bf801661dd2d704a` da infra.
- A execução inicial foi manual a partir da feature. O gatilho automático a cada push em `develop` passa a valer após integrar o PR. Não foi feito merge.

## Evidências

| Verificação | Resultado |
| --- | --- |
| [CI e deploy completo do backend](https://github.com/WayMakers-Hackaton/smartway-backend/actions/runs/48604062803) | Maven, build/scan HIGH/CRITICAL e deploy aprovados |
| [CI independente do PR](https://github.com/WayMakers-Hackaton/smartway-backend/actions/runs/48604042294) | Maven e build/scan aprovados; deploy não é acionado por PR |
| [CI da implementação da infra](https://github.com/WayMakers-Hackaton/smartway-infra-config/actions/runs/48603910174) | Seis jobs aprovados: scripts e cinco roots Terraform |
| Guard do rollout | Nove testes aprovados, incluindo recuperação de apply parcial e rejeição de alterações indevidas |
| Develop | `smartway-develop-api:6`, uma tarefa, rollout COMPLETED |
| HTTPS develop | Readiness/liveness UP, duas rotas e JSON UTF-8 com “Praça Central” |
| Inputs locais develop | Digest sincronizado; plano Terraform final sem alterações |
| Produção, conferida por leitura | `smartway-production-api:2`, uma tarefa, rollout COMPLETED e checks HTTPS aprovados |

Digest implantado em develop:

```text
sha256:ec8730a77c45320fbb1190f79790a30a724a2bc43c343386c9e4ab4643e4205c
```

Os dados estruturados estão em [pipelines-verification-2026-12-10.json](pipelines-verification-2026-12-10.json).

## Controles e recuperação

A imagem escaneada é preservada como artefato privado e publicada por OIDC, sem chave AWS permanente. O guard valida o plano antes do apply. As gravações ficam limitadas à imagem, ao state de develop e à revisão do serviço. A role não pode editar IAM, modificar banco/rede, ler valores de segredos ou implantar em produção.

As leituras exigidas pelo refresh e pelo acompanhamento do ECS foram corrigidas. O provider exige `DescribeTaskDefinition` com `Resource: *`; a consulta fica limitada à região. As consultas de deployments/revisions ficam limitadas ao serviço de develop. As revisões anteriores da API são preservadas com `skip_destroy=true`, sem conceder `DeregisterTaskDefinition`. A recuperação de registros `deposed` com retenção foi exercitada no apply final; não desativou as revisões no ECS.

A espera do Environment e os erros internos do GitHub observados durante a configuração foram superados. O PR foi criado e a execução final concluiu às 17:35 UTC com sucesso. Os cancelamentos intermediários eram das tentativas substituídas e de CI duplicado; não houve cancelamento de um apply em execução.

## Próxima integração

Integrar o PR #10 em `develop` habilita o deploy automático após os testes. Produção continua manual pelo roteiro operacional. As Actions manuais de produção ainda exigem uma role e variáveis próprias antes do uso; essa configuração não foi habilitada nesta etapa.

O fluxo e os limites de acesso estão descritos em [pipelines.md](pipelines.md).
