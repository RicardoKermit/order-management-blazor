# Correspondência entre fontes e modelo PostgreSQL

Esta estrutura é um **subconjunto funcional**, não uma reprodução da base PHC. Foram consultados a especificação "App de Encomendas e Preparação (PHC)", os listados de tabelas PHC disponibilizados e o guia de triggers da BDPRNTESTE.

| Tabela local | Fonte principal | Campos utilizados | Observação |
|---|---|---|---|
| `phc.cl` | `CL PHC.pdf` | `NO`, `ESTAB`, `NOME`, `NCONT`, `EMAIL`, `TELEFONE`, `MORADA`, `CODPOST`, `LOCAL`, `PRECO` | Dados fictícios; leitura na v1 |
| `phc.st` | `ST PHC.pdf` | `REF`, `DESIGN`, `EPV1`, `PV1`, `STOCK`, `QTTCLI`, `TABIVA`, `BLOQUEADO` | Campos de artigo e reservas globais |
| `phc.sa` | Especificação §5/§7 e guia de triggers | `REF`, `ARMAZEM`, `STOCK`, `RESCLI` | Estrutura **inventada para o laboratório**: não foi fornecido o PDF da tabela SA |
| `phc.ts` | `TS PHC.pdf` | `NDOS`, `NMDOS`, `RESCLI`, `STOCKS` | Configuração mínima do dossier |
| `phc.bo` | `BO PHC.pdf` | `NDOS`, `NMDOS`, `BOANO`, `OBRANO`, `NO`, `ESTAB`, `NOME`, `DATAOBRA`, `ETOTALDEB`, `ETOTAL`, `FECHADA` | Cabeçalho de encomenda |
| `phc.bo2` | `BO2 PHC.pdf` | `ANULADO` | Restante estrutura não replicada |
| `phc.bo3` | `BO3 PHC.pdf` | Chave de ligação | Placeholder sem outros campos para a v1 |
| `phc.bi` | `BI PHC.pdf` | `BOSTAMP`, `REF`, `DESIGN`, `QTT`, `QTT2`, `EPU`, `ETTDEB`, `TABIVA`, `IVA`, `ARMAZEM`, `RESCLI`, `EMCONF`, `FECHADA`, `OBISTAMP` | Linha de encomenda |
| `phc.bi2` | `BI2 PHC.pdf` | Chave de ligação | Placeholder sem outros campos para a v1 |
| `phc.ft` | `FT PHC.pdf` | `FNO`, `NDOC`, `NMDOC`, `NO`, `FDATA`, `TOTAL` | Fatura **simulada**, não certificada |
| `phc.fi` | `FI PHC.pdf` | `FTSTAMP`, `BISTAMP`, `REF`, `QTT` | Quantidade faturada associada à encomenda |
| `app.*` | Especificação §5–§8 | Eventos e auditoria | Modelo novo, não existente nos listados PHC |

Os identificadores `BOSTAMP`, `BISTAMP`, `FTSTAMP` e `FISTAMP` são usados como chaves de simulação. Os PDF PHC listam campos de negócio e podem não apresentar todos os campos internos de identificação.

## Regras consideradas

- RN-01: estado calculado por encomenda a partir de quantidade separada, faturada e fecho.
- RN-02: disponibilidade estimada com `stock - rescli`, descontando a reserva da própria linha.
- RN-05: preço especial (a fonte real não foi definida), senão tabela; manual permitido.
- RN-06: separação com bloqueio de linha e limite à quantidade encomendada.
- RN-07: libertação com bloqueio de linha e limite à quantidade separada.
- RN-08: faturação externa; as faturas do laboratório são apenas dados de teste.
- RN-09: identificação de inconsistências quando se altera a quantidade.
- RN-10: registo de eventos e auditoria.

A numeração anual e a escrita real de dossiers PHC (RN-03/RN-04) **não foram implementadas** nesta primeira fase; exigiriam replicar comportamento do PHC que não é garantido pelos listados dos campos.

## Limitações relevantes

1. Os **triggers nativos** do SQL Server/PHC não foram migrados. Alguns dependem de mais tabelas, flags e lógica do PHC do que os PDF expõem.
2. A aplicação de demonstração **não deve ser ligada à produção PHC**. A futura substituição de PostgreSQL pelo SQL Server real exigiria um adaptador específico e validação separada.
3. O modelo usa um armazém e IVA de 23% só para dados sintéticos, não sendo um motor de cálculo fiscal.
4. A vista `app.v_order_lines` é uma aproximação útil para a UI; não faz alocação competitiva de stock entre encomendas.
5. Os dados da coluna `QTT2` da simulação acompanham a faturação fictícia, conforme a interpretação da especificação. A semântica real de QTT2 depende do dossier/configuração PHC.
