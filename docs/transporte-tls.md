# Transporte TLS do LetoDBf

As compilações pelos arquivos `.hbp` usam TLS 1.3 com
ChaCha20-Poly1305 por padrão. É necessário instalar os cabeçalhos e as
bibliotecas do OpenSSL 1.1.1 ou superior. Recomenda-se uma versão
mantida do OpenSSL. Ao vincular uma aplicação à biblioteca estática
RDD/C API, inclua também `ssl` e `crypto` nas bibliotecas do projeto.

## Configuração

No servidor, configure as variáveis de ambiente antes de iniciar o processo.

```bash
export LETO_TLS_CERT=/caminho/servidor-chain.pem
export LETO_TLS_KEY=/caminho/servidor-key.pem
```

O certificado deve corresponder ao nome DNS ou endereço IP utilizado
pelos clientes, por meio da extensão Subject Alternative Name. Proteja
a chave privada com permissões restritas.

No cliente, a cadeia de confiança do OpenSSL é usada por padrão. Para
uma autoridade certificadora privada, configure o arquivo PEM.

```bash
export LETO_TLS_CA=/caminho/ca.pem
```

No Windows, configure as mesmas variáveis no ambiente do processo ou
do serviço. A instalação do OpenSSL deve disponibilizar a cadeia de
confiança ou o arquivo indicado em `LETO_TLS_CA`. Os comandos de
administração do servidor também precisam confiar no certificado e
usar um endereço presente nele.

Não há fallback automático. Certificados inválidos, nomes incorretos
e ausência de chave ou certificado no servidor impedem a conexão.

Os contextos TLS são reutilizados quando os caminhos e os metadados dos
arquivos de certificado, chave ou CA permanecem iguais. Alterações
invalidam o contexto para novas conexões. Conexões existentes continuam
usando a sessão já estabelecida. A cadeia de confiança padrão do sistema
é carregada a cada conexão quando `LETO_TLS_CA` não está definido.

## Compatibilidade

Para conectar a uma instalação antiga, configure explicitamente
`LETO_TRANSPORT=legacy` nos processos que devem usar o protocolo antigo.
Esse modo permite comunicação sem TLS. A proteção do transporte legado
depende da configuração de criptografia antiga, incluindo
`Crypt_Traffic`. Use apenas durante a migração.

TLS protege toda a conexão principal. No protocolo TLS atualizado, o
desafio inicial e as senhas de login e administração seguem dentro do
túnel autenticado, sem cifragem Blowfish adicional. A parada utiliza
um token vinculado à sessão TLS. O protocolo legado continua disponível
somente quando selecionado explicitamente.

Cliente e servidor TLS precisam anunciar o protocolo TLS. A versão nova
recusa servidores TLS que não anunciem esse protocolo. Quando ambos
anunciam SCRAM, o login usa SCRAM-SHA-256 dentro do túnel. Clientes TLS
anteriores continuam usando a senha dentro do túnel para compatibilidade.

## Contas e migração

Compilações com TLS armazenam verificadores SCRAM-SHA-256 com salt
aleatório e 4.096 iterações de PBKDF2. O formato do verificador segue
o formato textual do PostgreSQL. A senha é usada como sequência de
bytes, sem SASLprep. O protocolo de mensagens é próprio do LetoDBf.

Ao abrir um arquivo antigo, o servidor converte os verificadores em
memória. O arquivo é gravado no novo formato na próxima alteração de
conta ou ao executar `Leto_UserFlush()` com acesso administrativo.
Antes da primeira substituição, uma cópia do arquivo antigo é criada
com o sufixo `.pre-scram`. Se a conversão ou a cópia falhar, a gravação
é recusada. Preserve essa cópia em local protegido.

O arquivo novo começa com `LETO-SCRAM-1` e contém nomes, permissões e
verificadores. Proteja o arquivo e seu diretório contra acesso indevido.
Em Unix, o arquivo novo é criado com permissão 0600. No Windows, restrinja
a ACL do diretório. Versões antigas do servidor não leem o formato novo.
Para voltar, pare o servidor e restaure a cópia anterior, considerando
que alterações posteriores de contas serão perdidas. Faça backup antes
de atualizar e teste a migração em uma cópia dos dados.

A compactação LZ4 continua disponível. A conexão auxiliar legada de
erros e verificação de processo não é utilizada no modo TLS.

## Verificação

Compile `tests/test_tls_transport.prg` com a biblioteca RDD TLS e as
bibliotecas OpenSSL. Execute contra um servidor de testes com o CA
configurado. O teste cria uma tabela temporária, grava e lê campos memo
grandes e remove a tabela após sucesso. Com o argumento `reject`, verifica
que a conexão é recusada.

```bash
hbmk2 tests/test_tls_transport.prg -L<caminho-da-lib> -lrddleto -lssl -lcrypto
./test_tls_transport servidor:2812
./test_tls_transport servidor:2812 zip
./test_tls_transport servidor:2812 reject
```

Para o segundo comando, retire a configuração de confiança de uma CA
privada ou use um certificado cujo nome não corresponda ao servidor.
Execute os testes com uma base descartável.


O teste criptográfico independente pode ser executado com

```bash
cc -DLETO_TLS=1 -Iinclude source/common/letoscram.c tests/test_scram.c -lcrypto -o /tmp/test-scram
/tmp/test-scram
```

O teste de login em `tests/test_tls_auth.prg` cobre senha válida e
inválida. Use apenas um servidor de teste e um arquivo de contas
descartável.
