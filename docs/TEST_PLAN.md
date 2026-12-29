# Plano de validação V2

## Testes SQL automatizados

Executar na raiz do projeto:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Test-Lab.ps1
```

Confirma os resultados PASS para a criação transacional, origens de preço, IVA, reservas, auditoria, correção de preparação, libertação individual e conjunta, rejeição de excesso, numeração simultânea, preparação e libertação simultâneas e fecho concorrente. A base de testes é independente.

## Teste funcional no Blazor

| Passo | Resultado esperado |
|---|---|
| Abrir Encomendas | Lista inicial não concluídas, 25 registos por página |
| Filtrar por cliente, número, estado e datas | Resultados coerentes; limpar repõe filtros |
| Abrir a encomenda 17/2026 | Preparações e libertações existentes preservadas |
| Consultar Clientes e Artigos | Pesquisa e fichas funcionam |
| Criar para cliente n.º 1 | Nome NorteByte (Demo) selecionado |
| Adicionar DEMO-0001 | Origem Tabela |
| Adicionar DEMO-0002 | Origem Especial |
| Adicionar DEMO-0003 com preço manual | Origem Manual; IVA 23% |
| Alterar quantidade ou preço de uma linha | Totais atualizados |
| Repetir uma referência | Rejeição e indicação para editar |
| Adicionar quantidade superior ao stock disponível | Aviso, sem bloqueio por stock |
| Gravar | Nova encomenda com número único, linhas e registo de criação |
| Preparar 2 unidades de uma linha com 3 | Preparado = 2 e pendente = 1 |
| Corrigir 1 unidade | Preparado = 1 |
| Libertar 1 unidade | Libertado = 1; correção abaixo do libertado não permitida |
| Preparar outra linha e libertar tudo | Quantidades preparadas não libertadas passam a libertadas |
| Tentar concluir encomenda incompleta sem motivo | Bloqueio |
| Concluir com confirmação e motivo | Fechada, ações indisponíveis e reservas pendentes libertadas |
| Abrir histórico | Ações anteriores, utilizador, data e motivo presentes |
| Reduzir largura do browser | Navegação acessível e tabelas com deslocamento horizontal |

## Diagnóstico somente de leitura

```sql
SELECT o.obrano, o.boano, o.fechada, o.status
FROM app.v_orders o
ORDER BY o.boano DESC, o.obrano DESC;

SELECT s.ref, s.qttcli, COALESCE(w.total, 0) AS warehouse_reserved
FROM phc.st s
LEFT JOIN (SELECT ref, SUM(rescli) AS total FROM phc.sa GROUP BY ref) w
    ON w.ref = s.ref
WHERE s.qttcli <> COALESCE(w.total, 0);

SELECT user_id, action, entity_id, details, created_at
FROM app.audit_log
ORDER BY created_at DESC
LIMIT 20;

SELECT bistamp, ref, ordered, picked, released, billed
FROM app.v_order_lines
WHERE inconsistent;
```

A segunda query deve devolver zero registos. A última pode apresentar inconsistências nos dados que já existiam; a aplicação não tenta corrigi-las automaticamente.

## Limites de validação

Os testes SQL estão incluídos, mas não foram executados pelo autor do pacote. A compilação e a inspeção visual também estão pendentes. Não confundir revisão estática com testes aprovados.
