# Instalação

## Requisitos

Debian 13 Trixie `amd64`, Apache2 instalado, acesso administrativo e internet. Verifique o ambiente sem alterá-lo:

```bash
bash scripts/diagnose.sh
```

## Instalação automatizada

Na raiz do projeto, execute `sudo bash scripts/install.sh`. Se aparecer o menu do repositório MySQL, escolha `mysql-8.4-lts`, sem selecionar Cluster. Guarde a senha root solicitada e abra [www.meusistema.local](http://www.meusistema.local) no navegador da máquina.

O instalador preserva servidores e bancos existentes e interrompe ao detectar conflitos. Ele não substitui MariaDB, não redefine senhas e não executa `apt upgrade`. Se falhar, consulte a etapa indicada antes de executá-lo novamente.

## Instalação manual

Use esta alternativa em uma máquina sem conflitos. Confirme que não existem outro servidor de banco, banco `task_manager`, conta `task_manager_app`, VirtualHost ou diretório de outro projeto com os mesmos nomes. Preserve dados existentes e resolva conflitos antes de continuar. Se `sudo apache2ctl -M` mostrar `mod_php`, avalie o conflito antes de configurar o PHP-FPM.

### 1. PHP e MySQL

```bash
sudo apt update
sudo apt install -y php-cli php8.4-fpm php-mysql curl ca-certificates gnupg
curl -fsSLO https://dev.mysql.com/get/mysql-apt-config_0.8.40-1_all.deb
echo '41a796dd6ea681aef4675d3b0b27924873d4f9777e524facf7693eabdf232e93  mysql-apt-config_0.8.40-1_all.deb' | sha256sum -c -
```

Prossiga somente se o hash estiver correto. O pacote inicial é baixado por HTTPS; essa conferência não é uma verificação GPG separada. Instale-o e selecione `mysql-8.4-lts`:

```bash
sudo apt install ./mysql-apt-config_0.8.40-1_all.deb
sudo apt update
apt-cache policy mysql-community-server
```

Confirme que o candidato é MySQL 8.4 para Debian 13, vindo de `repo.mysql.com`. Então instale o servidor e inicie os serviços:

```bash
sudo apt install -y mysql-community-server mysql-server
sudo systemctl start mysql php8.4-fpm
```

O APT deve verificar as assinaturas dos repositórios. Caso a versão do pacote de configuração não esteja disponível, confira a [página oficial da Oracle](https://dev.mysql.com/downloads/repo/apt/), a compatibilidade com Trixie e a integridade da nova versão. Atualize o nome, a URL e o SHA-256 em `scripts/install.sh` antes de usá-la.

### 2. Banco e credenciais

Na raiz do projeto, acesse o MySQL por socket com `sudo env MYSQL_HISTFILE=/dev/null mysql` ou, se root usar senha, com `MYSQL_HISTFILE=/dev/null mysql -u root -p`. Confira `SHOW DATABASES;` e `SELECT User, Host FROM mysql.user WHERE User = 'task_manager_app';`. Se o banco ou a conta já existir, interrompa e verifique a quem pertence.

No terminal MySQL, substitua `SENHA_SEGURA` por uma senha forte, sem aspas simples ou barra invertida:

```sql
source database/schema.sql
source database/seed.sql
CREATE USER 'task_manager_app'@'127.0.0.1' IDENTIFIED BY 'SENHA_SEGURA';
GRANT SELECT, INSERT, UPDATE, DELETE ON task_manager.* TO 'task_manager_app'@'127.0.0.1';
QUIT;
```

Importe `seed.sql` somente na primeira preparação. Se uma conta com o mesmo nome já existir, não altere sua senha automaticamente. As operações de criação de usuário podem ser registradas nos logs do servidor.

Crie a configuração fora do diretório público:

```bash
sudo install -d -o root -g www-data -m 0750 /etc/task-manager
sudoedit /etc/task-manager/database.php
```

Informe a mesma senha no arquivo:

```php
<?php
return ['username' => 'task_manager_app', 'password' => 'SENHA_SEGURA'];
```

```bash
sudo chown root:www-data /etc/task-manager/database.php
sudo chmod 0640 /etc/task-manager/database.php
```

A aplicação conecta ao banco `task_manager` por TCP em `127.0.0.1`. A conta acima tem acesso apenas às operações necessárias. Não publique o arquivo de configuração.

### 3. Apache e endereço local

Copie os arquivos e ative o VirtualHost, após confirmar que os caminhos não pertencem a outro projeto:

```bash
sudo install -d -m 0755 /var/www/task-manager/public/assets /var/www/task-manager/src
sudo install -m 0644 public/index.php public/actions.php /var/www/task-manager/public/
sudo install -m 0644 public/assets/style.css /var/www/task-manager/public/assets/
sudo install -m 0644 src/database.php /var/www/task-manager/src/
sudo install -m 0644 config/apache/task-manager.conf /etc/apache2/sites-available/
sudo a2enmod proxy proxy_fcgi
sudo a2ensite task-manager.conf
sudo apache2ctl configtest && sudo systemctl start apache2 && sudo systemctl reload apache2
```

Recarregue o Apache somente se `configtest` não indicar erros. Verifique se o nome já possui outra entrada; em caso de conflito, não a sobrescreva. Faça um backup e adicione `127.0.0.1 www.meusistema.local` em `/etc/hosts`:

```bash
getent ahosts www.meusistema.local
sudo cp -an /etc/hosts /etc/hosts.task-manager.bak
sudoedit /etc/hosts
getent ahosts www.meusistema.local
curl --noproxy '*' -i http://www.meusistema.local
```

A instalação manual não cria a identificação usada pelo instalador. Se executá-lo depois, ele poderá interromper ao encontrar os arquivos ou o banco existentes.

## Problemas comuns

- **APT ou repositório:** confira internet, arquitetura e origem dos pacotes. Não desative a verificação de assinaturas.
- **Porta 80 ou 3306 ocupada:** use `sudo ss -lntp` e identifique o serviço antes de alterar algo.
- **Apache, PHP-FPM ou HTTP 500:** confira `sudo apache2ctl configtest`, o estado dos serviços e o log do site. Se `mod_php` estiver ativo, avalie conflitos antes de mudar módulos.
- **Access denied, banco ou tabela ausente:** confira o usuário, o arquivo protegido e `USE task_manager; DESCRIBE tasks;` no MySQL. Não redefina senhas ou recrie bancos desconhecidos.
- **Endereço ou VirtualHost:** confira `getent ahosts www.meusistema.local` e `sudo apache2ctl -S`. O acesso configurado é local e usa HTTP.

Veja os comandos de verificação em [COMMANDS.md](COMMANDS.md). A instalação exige internet; o funcionamento da aplicação sem internet após a instalação ainda precisa ser testado.
