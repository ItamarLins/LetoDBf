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

## Compatibilidade

Para conectar a uma instalação antiga, configure explicitamente
`LETO_TRANSPORT=legacy` nos processos que devem usar o protocolo antigo.
Esse modo permite comunicação sem TLS. A proteção do transporte legado
depende da configuração de criptografia antiga, incluindo
`Crypt_Traffic`. Use apenas durante a migração.

TLS protege toda a conexão principal. A autenticação do protocolo
LetoDBf ainda contém operações Blowfish legadas dentro do túnel TLS.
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
