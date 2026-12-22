# Transações LETO com visibilidade e recuperação

## Estado atual

O cliente acumula operações até o commit. O servidor aplica o lote em
`leto_Transaction()` em `source/server/letofunc.c`. Em tabelas abertas
exclusivamente, sem autoincremento, o cliente pode determinar o número
físico e manter a imagem das inserções até o commit. Há navegação natural
e por tags de campo numérico, data ou lógico nas condições já suportadas
pelo índice transacional. Filtros e outras ordens são recusados durante
a navegação dessas inserções.

O mesmo suporte funciona em tabelas compartilhadas quando a aplicação
já mantém um `FLock()` sobre a tabela. O cliente consulta a contagem
física sob esse lock antes da primeira inserção. Nenhum lock de arquivo
adicional é adquirido automaticamente.

Com `Share_Tables=0`, o servidor reserva números de registros para uma
transação por tabela. Outros clientes podem ler os registros confirmados e
atualizar registros existentes sob os locks usuais. Uma inserção concorrente
na mesma tabela é recusada até o fim da reserva. O cliente não adquire
`FLock()` automaticamente nesse modo. A reserva exige uma tabela sem
autoincremento e um servidor com suporte ao protocolo. Com
`Share_Tables=1`, outros programas podem alterar o arquivo diretamente,
portanto a reserva não é oferecida e permanece o comportamento anterior.

O teste `tests/test_transaction_appends.prg` cobre aliases, memo, busca,
commit, rollback e reutilização da reserva. O teste de isolamento aceita
`--reservations` para verificar que outro cliente não consome a reserva.
O teste `tests/test_transaction_exclusive_appends.prg` cobre as inserções
exclusivas, memo, reposicionamento, busca, commit e rollback.
`tests/test_transaction_locked_appends.prg` cobre o caso com `FLock()`.
O teste de isolamento aceita `--file-lock` para verificar dois clientes.

O servidor valida referências e locks de registros existentes antes de
aplicar o lote. Antes de alterar um registro, guarda em memória os valores
dos campos envolvidos e o estado de exclusão. Em falhas retornadas pelo
RDD durante a aplicação ou o flush, tenta desfazer os comandos na ordem
inversa. Inserções já realizadas são marcadas como excluídas, sem truncar
o arquivo. Falhas no próprio desfazimento são registradas no log.

Esse desfazimento é limitado ao processo em execução. Uma queda, erro
de E/S durante o desfazimento ou interrupção por exceção da VM pode
deixar alterações aplicadas. Não há recuperação automática após reinício
nem garantia de atomicidade ou isolamento Read Committed.

A proteção de manutenção registrada no servidor impede os comandos de
manutenção suportados enquanto clientes atualizados mantêm transações
abertas. Ela não fornece versões de registros nem recuperação de arquivos.

## Requisitos para a implementação

1. O servidor deve possuir a identidade e o estado de cada transação.
   Associar operações e locks à conexão e às tabelas, inclusive quando uma
   área é reaberta ou há mais de um alias para o mesmo arquivo.
2. Para inserções, reservar o número físico sob o controle do servidor e
   registrar a reserva antes de alterar o DBF. O escritor deve encontrar
   suas próprias inserções por número, navegação e índice. Os demais
   clientes devem enxergar EOF ao acessar diretamente uma reserva alheia.
   Rollback não pode truncar o DBF se outros usuários já anexaram registros.
3. Para atualizações, conservar a imagem confirmada e as chaves antigas
   enquanto houver alterações pendentes. Todas as formas de leitura,
   inclusive expressões, filtros, agregações e navegação CDX, devem aplicar
   a mesma regra de visibilidade. Tags condicionais, únicas e customizadas
   precisam de testes próprios.
4. Registrar no log durável as informações necessárias à recuperação antes
   de alterar DBF, memo ou índice. Registrar a decisão de commit e definir
   a ordem de sincronização do log e dos arquivos. A recuperação precisa
   ser idempotente, inclusive quando ocorre outra queda durante a recuperação.
   Não presumir que repetir uma operação RDD corrige uma página de índice
   parcialmente gravada. A estratégia de recuperação de índices e memos
   deve ser validada para cada formato suportado.
5. Coordenar a publicação da decisão entre todas as tabelas envolvidas.
   Leituras iniciadas após a publicação devem observar o estado confirmado.
   Reter os locks de escrita até a conclusão. Detectar resultado incerto
   quando a conexão cai durante o commit.
6. Executar recuperação exclusiva antes de aceitar conexões após uma
   falha. Definir como tratar arquivos ausentes, alterações externas,
   logs incompletos e falhas de E/S. Na dúvida, impedir a abertura dos
   arquivos afetados e preservar o log para diagnóstico.

## Validação necessária

O teste de inserções deve passar com múltiplas inserções, reposicionamento,
memórias de campo memo, aliases e rollback. Testar também leitores
independentes, chaves alteradas, índices únicos, múltiplas tabelas e
desconexão durante cada fase. Para recuperação, interromper um servidor
descartável em pontos controlados de escrita, sincronização, publicação
e recuperação. Verificar DBF, memo e todas as tags após cada reinício.

Estas etapas são requisitos de projeto. O mecanismo descrito ainda não
está implementado.

O teste de aceitação Linux `tests/run_transaction_crash.py` agora simula
uma queda após a primeira escrita e reinicia o servidor sobre o mesmo
DataPath temporário. Após compilar `rddleto.hbp`, execute
`python3 tests/run_transaction_crash.py`. O teste ainda falha porque
a primeira alteração permanece no DBF. Nenhuma recuperação automática
foi implementada por esse teste.
