# Projeto de encomendas — PostgreSQL e pgAdmin em Docker

Este pacote instala um **laboratório de desenvolvimento com dados exclusivamente fictícios**, preparado para uma futura aplicação Blazor. Não inclui ainda a aplicação C#.

## Começar completamente do zero (Windows + Docker Desktop)

**Atenção: os comandos seguintes apagam todas as tabelas e os dados guardados nos volumes Docker deste projeto.** Se tiveres alterações importantes, faz primeiro uma cópia.

1. Abre o Docker Desktop e confirma que está a funcionar.
2. Abre o PowerShell **na pasta antiga** `C:\Users\ricar\Desktop\blazor_postgres_encomendas`.
3. Apaga os containers e os volumes anteriores deste projeto:

```powershell
# Run in the old project folder

docker compose down -v --remove-orphans
```

4. Fecha o PowerShell, apaga a pasta antiga `blazor_postgres_encomendas` do Ambiente de Trabalho e **extrai o ZIP novo** para o Ambiente de Trabalho. Deve ficar uma única pasta `blazor_postgres_encomendas` (e não uma pasta dentro de outra com o mesmo nome).
5. Abre o PowerShell dentro da pasta **nova** e cria o ficheiro de configuração:

```powershell
Copy-Item .env.example .env
notepad .env
```

6. No Bloco de Notas, substitui as duas palavras-passe de exemplo por palavras-passe **fortes e diferentes**. Podes manter o resto:

```dotenv
POSTGRES_DB=orders_lab
POSTGRES_USER=orders_user
POSTGRES_PASSWORD=replace-with-a-unique-local-password
POSTGRES_PORT=5432

PGADMIN_EMAIL=admin@example.test
PGADMIN_PASSWORD=replace-with-another-unique-local-password
PGADMIN_PORT=5050
```

7. Guarda o `.env` e cria os dois containers:

```powershell
docker compose config --quiet
docker compose up -d
docker compose ps
```

O PostgreSQL deverá ficar `Up (healthy)`. O pgAdmin deverá ficar `Up`.

## Entrar no pgAdmin

Abre **http://localhost:5050** no navegador.

- Email: o valor `PGADMIN_EMAIL` do `.env` (por omissão `admin@example.test`)
- Palavra-passe: o valor `PGADMIN_PASSWORD` do `.env`

O servidor **Orders Lab PostgreSQL** é registado automaticamente a partir de `pgadmin/servers.json` no primeiro arranque. Expande o servidor na árvore do pgAdmin e, quando for pedida a palavra-passe da ligação, introduz **`POSTGRES_PASSWORD`** do `.env` (não a palavra-passe do pgAdmin).

Caminho: **Servers → Orders Lab PostgreSQL → Databases → orders_lab → Schemas → phc / app**.

No **Query Tool** da base `orders_lab`, executa:

```sql
SELECT status, COUNT(*) AS total
FROM app.v_orders
GROUP BY status
ORDER BY status;
```

O laboratório inclui **60 encomendas** em vários estados, **180 linhas**, **24 clientes**, **48 artigos**, **5 utilizadores** e **14 faturas simuladas**.

## Validar também pelo PowerShell

```powershell
docker compose exec postgres psql -U orders_user -d orders_lab -c "SELECT status, COUNT(*) FROM app.v_orders GROUP BY status ORDER BY status;"
```

Se alteraste `POSTGRES_USER` ou `POSTGRES_DB` no `.env`, ajusta o comando e `pgadmin/servers.json` antes da primeira inicialização.

Para executar testes automáticos de consistência, sem modificar permanentemente a BD:

```powershell
Get-Content db/tests/smoke_test.sql -Raw | docker compose exec -T postgres psql -v ON_ERROR_STOP=1 -U orders_user -d orders_lab
```

## Estrutura

```text
blazor_postgres_encomendas/
├── .env.example
├── docker-compose.yml
├── pgadmin/
│   └── servers.json
├── db/
│   ├── init/
│   │   ├── 00_schema.sql
│   │   ├── 01_seed.sql
│   │   ├── 02_views.sql
│   │   └── 03_functions.sql
│   └── tests/
│       ├── queries.sql
│       └── smoke_test.sql
├── docs/
│   └── source_mapping.md
└── generate_seed.py
```

Os scripts `db/init` executam-se automaticamente **apenas na criação do volume PostgreSQL**. Se os editares e executares apenas `docker compose restart`, não são aplicados novamente.

Os schemas são:

- `phc`: subconjunto **simulado** de `cl`, `st`, `sa`, `ts`, `bo`, `bo2`, `bo3`, `bi`, `bi2`, `ft`, `fi`.
- `app`: utilizadores, preços fictícios, eventos de separação e libertação, fechos e auditoria.

Vistas úteis: `app.v_orders` e `app.v_order_lines`.

Funções de teste: `app.pick_line`, `app.release_line` e `app.close_order` (protótipos de laboratório, não regras de produção).

## Limitações e segurança

- **Não é uma cópia completa da BD do PHC**. As colunas e relações são um subconjunto funcional baseado nas fontes e na especificação. Lê `docs/source_mapping.md`.
- `SA` e `app.*` são modelos simplificados de laboratório. A fonte real de preços especiais do PHC continua por validar.
- Os triggers e toda a lógica fiscal/operacional do PHC **não foram migrados**.
- As faturas são simuladas, não certificadas. Não existe integração real com PHC nem aplicação Blazor neste ZIP.
- Ambas as portas são expostas apenas no `127.0.0.1` do teu computador: `5432` (BD) e `5050` (pgAdmin).
- Nunca publiques as palavras-passe em repositórios. O ficheiro `.env` está no `.gitignore`.
- **Não uses `docker compose down -v` depois de começares a guardar dados que queiras manter**: elimina os volumes deste projeto.

## Próxima fase — Blazor

Criar uma Blazor Web App com C# e Npgsql. No Windows, a ligação será através de `Host=localhost;Port=5432;Database=orders_lab;Username=orders_user`, utilizando a palavra-passe guardada em *user secrets* ou variáveis de ambiente.
