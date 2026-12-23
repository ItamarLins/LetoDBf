# Validação dos binários Windows sob Wine

Data de execução 23/12/2026. LetoDBf `5a26a4e`, Harbour `aa07904`
(`fork-master`), MinGW-w64 GCC 16 e Wine 10, arquitetura x86-64.

O cliente, o servidor e a versão de serviço foram compilados para Windows. Os testes usaram
um servidor local descartável e dados dentro do prefixo Wine, com
`LETO_TX_RECOVERY=1`, `Share_Tables=0` e `No_Save_WA=1`.

| Teste | Resultado |
| --- | --- |
| `test_currency` | Passou para DBF e VFP |
| `test_lost_connection` | As 12 operações retornaram erro 1000 |
| `test_open` | Passou com as opções padrão |
| `test_transaction_appends` | Passou |
| `test_transaction_collation` | Passou |
| `test_transaction_isolation` | Dois clientes passaram nos modos normal, locked e reserved |
| `test_transaction_guard_disconnect` | O observador passou após encerrar o cliente dono |
| `test_transaction_crash` | Recuperação passou após quedas injetadas nas posições 1 e 4; commit posterior passou |

A compilação do servidor emitiu um aviso de variável possivelmente alterada
por `longjmp` em `source/server/leto_2.c`.

O armazenamento do Wine usa o sistema de arquivos do host. Ainda é necessária
uma execução em Windows nativo com volume NTFS para validar as garantias de
recuperação nesse ambiente. O serviço Windows também não foi executado como
serviço do sistema.

Em Windows, o teste de recuperação específico do projeto está em
`tests/run_transaction_crash_windows.py`. Compile `rddleto.hbp` antes de executá-lo.
