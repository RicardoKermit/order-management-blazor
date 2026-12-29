# Orders Lab V2 — Blazor e PostgreSQL

Aplicação local de gestão de encomendas, preparação e libertação de artigos. Stack: .NET 10, Blazor Interactive Server, Dapper, Npgsql, PostgreSQL 17 e Docker. A interface está em português de Portugal e o código em inglês.

A V2 foi construída sobre o esquema inicial do laboratório. Não é uma ligação ao PHC real, nem um sistema de faturação certificado.

## 1. Atualizar o laboratório existente (recomendado)

Não reinstales o Docker nem apagues os volumes existentes. Extrai este ZIP para uma **pasta diferente** da pasta do teu repositório, por exemplo `C:\Users\ricar\Desktop\OrdersLab_V2`.

Fecha a aplicação Blazor antiga (Ctrl+C no terminal onde está a correr).

Abre um PowerShell na pasta extraída e confirma que o PostgreSQL está em execução:

```powershell
docker ps
```

O nome esperado do contentor é `orders-demo-postgres`. A base é `orders_lab` e o utilizador é `orders_user`.

**Primeiro, testa numa base temporária independente.** Lê o script antes de o executar:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-Lab.ps1
```

O script cria uma base com nome aleatório, carrega os dados de demonstração, corre os testes e remove apenas essa base. Não utiliza a tua base existente. Se falhar, para e analisa a mensagem de erro. Podes usar `-KeepDatabase` para investigar a base temporária no pgAdmin.

Depois de obteres `ALL LAB TESTS PASSED`, aplica a migração à base atual:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Apply-Migration.ps1
```

O script exporta um backup PostgreSQL em formato custom para `backups\`, verifica o conteúdo do backup e só depois executa `db/migrations/04_complete_lab.sql`. A migração é transacional, não elimina tabelas nem encomendas, não repete o seed e pode ser executada novamente.

Se os teus nomes forem diferentes, passa `-Container`, `-Database` e `-User` conforme necessário. O teste também aceita `-Container` e `-User`.

**Nunca executes** `docker compose down -v` nem os ficheiros `00_schema.sql` ou `01_seed.sql` sobre a base de dados que já estás a utilizar. Estes ficheiros servem para instalações novas.

## 2. Configurar e correr o Blazor

Na raiz extraída:

```powershell
cd OrdersWeb
dotnet --list-sdks
dotnet restore
dotnet build
```

A versão esperada do SDK é 10.x. A V2 tem um UserSecretsId próprio. Configura a ligação com **a tua password real do PostgreSQL**, só no teu computador:

```powershell
dotnet user-secrets set "ConnectionStrings:OrdersDb" 'Host=localhost;Port=5433;Database=orders_lab;Username=orders_user;Password=YOUR_PASSWORD'
```

Substitui `YOUR_PASSWORD` e confirma a porta com `docker ps`. A password do PostgreSQL não é necessariamente a do pgAdmin. Não adiciones a string de ligação ao Git. Não partilhes a password. Se a password contiver caracteres especiais da sintaxe de strings de ligação, coloca-a entre aspas duplas dentro do valor.

```powershell
dotnet run
```

Abre `http://localhost:5080` e confirma o endereço indicado pelo terminal. Para abrir a solução no VS Code, usa `code .` na pasta OrdersWeb ou na raiz do laboratório.

## 3. O que está implementado

- Encomendas: lista paginada, pesquisa por número ou cliente, filtros por período e estado e indicadores de preparação.
- Clientes: pesquisa por número, nome ou NIF; ficha e últimas 20 encomendas; criação de encomenda diretamente a partir da ficha.
- Artigos: pesquisa por referência ou designação; stock, reservas, disponibilidade, preço de tabela e encomendas em aberto.
- Nova encomenda: cliente, data, artigos, edição/remoção de linhas antes da gravação, preço especial/tabela/manual, validação do preço no servidor, cálculo de IVA, totais e alerta de falta de disponibilidade.
- Gravação atómica de cabeçalhos, linhas, preço utilizado, reservas e auditoria. Numeração anual por dossier com bloqueio em PostgreSQL.
- Preparação e correção de quantidades, libertação parcial ou de todas as linhas preparadas; bloqueio dos excessos e das linhas inconsistentes.
- Fecho com confirmação e motivo obrigatório se não estiver totalmente preparada; libertação das reservas pendentes do laboratório.
- Histórico: criação, preparação, correções, libertações e fechos. Quantidades faturadas vêm dos documentos fictícios existentes.
- Interface adaptável a ecrãs diferentes, com validação e mensagens de erro.
- Sem login. As operações de escrita usam o utilizador de demonstração ativo definido em `Lab:DemoUserId` (por omissão 1).

## 4. Código e responsabilidades

```text
OrdersWeb/
  Components/Pages/       Páginas Razor interativas
  Components/Layout/      Navegação
  Models/                 Modelos de dados e de edição
  Repositories/           SQL parametrizado com Dapper
  Services/               Validações e regras de aplicação
  wwwroot/app.css         Estilos
  Program.cs              Injeção de dependências e configuração
db/
  init/                   Inicialização de uma base nova
  migrations/             Alterações para uma base existente
  tests/                  SQL de diagnóstico e testes
scripts/                  Backup, migração e testes
docs/                     Regras, correspondência com PHC e validação
```

Na criação de uma encomenda, a sequência é:

```text
NewOrder.razor -> OrderService -> OrderRepository -> app.create_order
```

Na preparação, correção, libertação ou fecho, o serviço chama a função SQL adequada. A base de dados volta a validar os limites dentro da operação, mesmo que dois utilizadores abram a mesma encomenda em simultâneo.

## 5. Integrar no teu Git depois de validar

Não percas o histórico do repositório inicial. Faz commit do estado atual e cria um ramo novo. No terminal da pasta original:

```powershell
git status
git switch -c feature/complete-orders-lab
```

Confirma que a árvore está limpa antes de prosseguir. Fecha as aplicações Blazor. A partir da pasta que contém este ZIP extraído, usa o script:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Install-ToRepository.ps1 -RepositoryPath "$HOME\Desktop\blazor_postgres_encomendas"
```

O script verifica que o repositório está limpo, conserva a pasta OrdersWeb anterior numa pasta de backup fora do repositório, substitui apenas o código Blazor e acrescenta os ficheiros de migração, testes e documentação. Não altera `.env`, os volumes Docker, a base de dados nem o histórico Git. Não é preciso repetir a migração se já a executaste.

Depois:

```powershell
cd "$HOME\Desktop\blazor_postgres_encomendas"
git status
git diff --stat
cd OrdersWeb
dotnet build
dotnet run
```

Depois de testar, faz Ctrl+C e confirma os ficheiros antes de os adicionar:

```powershell
cd ..
git add .
git diff --cached --stat
git commit -m "Complete orders lab workflow"
git push -u origin feature/complete-orders-lab
```

Não incluas segredos, backups, bin ou obj no commit. Confirma o remote Git através de `git remote -v`.

## 6. Instalação de raiz (apenas se não tens uma base existente)

Usa esta alternativa **só** se não há dados para preservar e os contentores com os nomes indicados não existem.

```powershell
Copy-Item .env.example .env
code .env
```

Indica passwords fortes e um endereço de email válido em `PGADMIN_EMAIL`. Guarda e corre:

```powershell
docker compose -p orders-lab-reinstall config --quiet
docker compose -p orders-lab-reinstall up -d
docker compose -p orders-lab-reinstall ps
```

O PostgreSQL fica na porta local 5433 e o pgAdmin em `http://localhost:5051`. No pgAdmin, a ligação interna ao PostgreSQL usa o host `postgres` e a porta 5432. O Docker inicializa a versão completa apenas quando o volume de PostgreSQL é criado de raiz.

## 7. Validação e limites

Lê `docs/TEST_PLAN.md` para verificar os cenários funcionais.

A estrutura continua a ser a simulação original: dossier 1, armazém 1, tabela de preços 1, IVA 23% (código 1), dados fictícios e preços especiais locais. A disponibilidade é indicativa, não uma alocação FIFO. Não se alteram stocks físicos ao preparar ou libertar; a faturação é externa e não se emitem documentos fiscais.

As escritas C# são permitidas apenas no ambiente Development. A aplicação de demonstração não tem autenticação nem distinção real entre utilizadores, está configurada para localhost e não deve ser exposta a terceiros, à Internet ou ligada diretamente ao PHC de produção.

A execução de .NET, PostgreSQL e Docker não estava disponível no ambiente em que este pacote foi criado. A revisão foi estática; é necessário executar os testes, compilar e validar a interface no teu computador.
