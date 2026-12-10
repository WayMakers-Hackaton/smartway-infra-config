# Bootstrap e deploy

O roteiro atual, com comandos, entradas e bloqueios, está em
[retomada-producao.md](retomada-producao.md). Não aplicar instruções históricas como se fossem o
estado atual. A ordem é: bucket de state → rede compartilhada → fundação de cada ambiente →
segredo → imagens aprovadas → definições paradas → bootstrap privado da role → ativação → aceite.

O bucket já existe e deve ser preservado. Em uma conta nova, o root `bootstrap` cria o bucket
com state local; só depois copiar `backend.tf.example`/`backend.hcl.example` e executar
`terraform init -migrate-state -backend-config=backend.tfbackend`. Conferir objeto remoto e backup
antes de remover qualquer cópia local. State, tfvars, planos e segredos não entram no Git.

Develop e produção MVP usam `database_initialization="startup"`, com uma única tarefa.
Os scripts SQL atuais do backend permanecem intactos. `database-bootstrap` somente cria/valida
`smartway_app`, sem SUPERUSER/CREATEDB/CREATEROLE, e testa sua senha. API não recebe owner.
Bootstrap existente não redefine senha indiscriminadamente; rotação exige procedimento coordenado.

CI de validação não precisa de credenciais AWS. CD/OIDC fica desativado até configurar roles,
GitHub Environments e policy revisada, incluindo leitura do state compartilhado da rede.
