# Deploy automático de produção

O backend usa o mesmo fluxo de CI antes de publicar em qualquer ambiente: testes Maven,
build da imagem Linux amd64 e scan com bloqueio de vulnerabilidades HIGH/CRITICAL.

- Push em `develop` publica e atualiza somente develop.
- Push em `main`, inclusive o gerado por merge de PR, publica e atualiza somente produção.
- PRs e pushes em branches de feature executam a CI sem deploy de produção.
- A execução manual existente permanece limitada a develop; produção exige um push em `main`.

O job de produção carrega o mesmo arquivo de imagem aprovado pelo scan, confere seu SHA-256
e publica no ECR de produção. Depois usa o digest imutável no plano Terraform, preserva o plano
no S3 privado e executa o controle de rollout antes do apply. O controle permite apenas a
imagem da API e a revisão do serviço; banco, rede, IAM, segredos e demais configurações exigem
uma operação própria. O bootstrap do banco não é executado novamente pela CI.

Depois do apply, a CI exige a task definition esperada saudável no ECS, readiness por HTTPS
e leituras das rotas da API. Um rollback automático do ECS é tratado como falha do deploy.
Revisões anteriores são retidas para recuperação. O MVP atual usa uma tarefa e SQL no startup;
o rollout para a tarefa antiga antes de iniciar a nova e pode causar breve indisponibilidade.
Rollback da imagem não desfaz mudanças de schema feitas pelo aplicativo.

## GitHub e identidade AWS

O Environment `production` do repositório `smartway-backend` aceita somente a branch `main`
e não exige aprovação humana por execução, conforme a automação solicitada.
A identidade OIDC usa os IDs imutáveis da organização e do repositório:

```text
repo:WayMakers-Hackaton@366505845/smartway-backend@1488896852:environment:production
```

A role `smartway-production-ci-deploy` é separada da role develop e é gerenciada pelo root
`bootstrap/ci-production`, no state `ci-production/terraform.tfstate`. O bootstrap da role é
feito pelo operador; a própria CI não pode editar IAM nem ampliar suas permissões.

As gravações são limitadas ao ECR de produção, ao state e planos de produção, ao registro de
revisões da família da API e à atualização do serviço de produção. PassRole fica restrito às
roles existentes da API. Leituras necessárias ao refresh são regionais ou limitadas aos
recursos existentes. A role não recebe acesso ao valor dos segredos, ao banco ou à escrita
no ambiente develop. A restrição de branches do Environment é parte do controle de acesso
e deve continuar limitada a `main`.

Variáveis de `production`, sem credenciais permanentes:

| Variável | Uso |
| --- | --- |
| `AWS_REGION` | `us-east-1` |
| `AWS_INFRA_ROLE_ARN` | Role exclusiva de deploy de produção |
| `STATE_BUCKET` | Bucket privado de state existente |
| `TFVARS_JSON` | Configuração pública revisada do ambiente já ativo, sem senhas ou tokens |

A imagem da API é substituída pelo digest recém-publicado. O bootstrap e sua imagem, domínio,
certificado, banco, backups, proteção contra exclusão e configuração de WAF são preservados.
O WAF continua desativado conforme a configuração previamente autorizada; habilitá-lo exige
uma mudança de infraestrutura separada.

## Integração e validação

A configuração do backend é integrada em `develop`; o próximo merge de `develop` em `main`
leva o workflow de produção junto com a versão do backend aprovada para lançamento.
Não é necessário publicar uma versão de teste em produção para configurar a automação.

A action privada é consumida por commit exato. Para atualizá-la, primeiro publicar e validar
o commit da infraestrutura e então atualizar a referência no workflow do backend.

Verificações locais:

```bash
python3 -m unittest discover -s tests -v
terraform -chdir=bootstrap/ci-production init -backend=false -lockfile=readonly
terraform -chdir=bootstrap/ci-production validate
terraform -chdir=bootstrap/ci-production test
```

Os testes conferem a identidade e o escopo IAM, a rejeição de chamadas fora de `main`/push,
o rollout explícito de produção e a recusa de mudanças de banco, task roles e circuito de rollback.
Antes de aplicar a role, revisar um plano do root separado com somente a criação da role/policy.
O plano de produção existente pode ser conferido sem apply pelo mesmo controle:

```bash
python3 scripts/review-ci-rollout.py environments/production /caminho/review.tfplan --environment production
```

Referências: [Environments e branches](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments),
[permissões ECS](https://docs.aws.amazon.com/service-authorization/latest/reference/list_ecs.html).
