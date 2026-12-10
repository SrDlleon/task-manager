#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
stage='inicialização'
temp_dir=''
cleanup() { [[ -z "$temp_dir" ]] || rm -rf -- "$temp_dir"; }
on_error() { local status_code=$?; printf '\n[ERRO] Etapa: %s (código %s). Consulte README.md antes de tentar novamente.\n' "$stage" "$status_code" >&2; cleanup; exit "$status_code"; }
trap on_error ERR
trap cleanup EXIT
fail() { printf '[ERRO] %s\n' "$*" >&2; exit 1; }
success() { printf '[OK] %s\n' "$*"; }
mysql_repo_selected() {
    local source_file
    for source_file in /etc/apt/sources.list /etc/apt/sources.list.d/*.list; do
        [[ -f "$source_file" ]] || continue
        if grep -Eq '^deb .*repo\.mysql\.com/apt/debian/?[[:space:]]+trixie[[:space:]].*mysql-8\.4-lts' "$source_file"; then
            return 0
        fi
    done
    return 1
}
[[ $# -eq 0 ]] || fail 'Este instalador usa a internet e não possui opção offline.'
[[ $EUID -eq 0 ]] || fail 'Execute sudo bash scripts/install.sh.'
project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$project_dir"
for file in database/schema.sql database/seed.sql config/apache/task-manager.conf public/index.php public/actions.php public/assets/style.css src/database.php; do [[ -f "$file" ]] || fail "Arquivo ausente: $file"; done
source /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 ]] || fail 'É necessário Debian 13 Trixie.'
arch=$(dpkg --print-architecture)
printf 'Debian %s; arquitetura: %s; kernel: %s\n' "$VERSION_ID" "$arch" "$(uname -m)"
[[ $arch == amd64 ]] || fail "MySQL 8.4 para Trixie não foi confirmado para $arch. Consulte o repositório Oracle antes de prosseguir."
command -v apache2ctl >/dev/null || fail 'Apache2 não encontrado. Instale-o pelos repositórios Debian antes de continuar.'
apache2ctl configtest >/dev/null 2>&1 || fail 'A configuração atual do Apache já apresenta erro; corrija-a primeiro.'

stage='verificações de conflitos antes das alterações'
printf '\nVerificação inicial (nenhuma senha será exibida):\n'
for service in apache2 mysql mariadb php8.4-fpm; do printf '  %-12s %s\n' "$service" "$(systemctl is-active "$service" 2>/dev/null || true)"; done
dpkg-query -W -f='${db:Status-Abbrev} ${binary:Package} ${Version}\n' '*mysql*server*' '*mariadb*server*' 2>/dev/null | grep '^ii ' || true
command -v php >/dev/null && php -v | head -n 1 || true
printf 'Portas 80 e 3306:\n'; ss -lntp 2>/dev/null | grep -E ':(80|3306)[[:space:]]' || true
if dpkg-query -W -f='${db:Status-Abbrev}' 'mariadb-server*' 2>/dev/null | grep -q ii || systemctl is-active --quiet mariadb; then
    fail 'MariaDB detectado. Não será removido ou substituído; preserve os dados e avalie a situação manualmente.'
fi
if dpkg-query -W -f='${db:Status-Abbrev}' 'mysql-server*' 'mysql-community-server*' 2>/dev/null | grep -q ii; then
    dpkg-query -W -f='${db:Status-Abbrev}' mysql-community-server 2>/dev/null | grep -q '^ii' || fail 'Servidor MySQL de origem desconhecida detectado; verifique manualmente.'
    [[ $(mysqld --version) == *'8.4.'* ]] || fail 'MySQL existente não é da série 8.4; nenhuma atualização automática será feita.'
    mysql_exists=1
else
    mysql_exists=0
    if systemctl is-active --quiet mysql || ss -lnt 2>/dev/null | grep -Eq ':3306[[:space:]]'; then fail 'Serviço MySQL ou porta 3306 em uso sem pacote Community reconhecido.'; fi
fi
if apache2ctl -M 2>/dev/null | grep -Eq 'php[0-9_]*_module'; then fail 'mod_php está ativo. Preserve os sites existentes e avalie o conflito com PHP-FPM antes de continuar.'; fi
if [[ -e /etc/apache2/sites-available/task-manager.conf && ! -f /etc/task-manager/project-owned ]]; then fail 'VirtualHost task-manager.conf já existe e não pertence comprovadamente a esta instalação.'; fi
if [[ -e /var/www/task-manager && ! -f /etc/task-manager/project-owned ]]; then fail '/var/www/task-manager já existe e não pertence comprovadamente a esta instalação.'; fi
if apache2ctl -S 2>&1 | grep -F 'www.meusistema.local' | grep -vF '/etc/apache2/sites-enabled/task-manager.conf' | grep -vF 'sites-enabled/task-manager.conf' >/dev/null; then fail 'Já existe outro VirtualHost para www.meusistema.local.'; fi
if awk 'BEGIN{bad=0} /^[[:space:]]*#/ {next} {for(i=2;i<=NF;i++) if($i=="www.meusistema.local" && $1!="127.0.0.1") bad=1} END{exit !bad}' /etc/hosts; then fail 'Entrada conflitante de www.meusistema.local em /etc/hosts.'; fi
if getent ahosts www.meusistema.local >/dev/null 2>&1 && getent ahosts www.meusistema.local | awk '$1 != "127.0.0.1" {bad=1} END{exit !bad}'; then fail 'O nome já resolve para outro endereço. Investigue DNS/hosts antes de continuar.'; fi

stage='atualização dos índices e dependências Debian'
apt-get update
packages=(php-cli php8.4-fpm php-mysql curl ca-certificates gnupg)
missing_packages=()
for package in "${packages[@]}"; do dpkg-query -W -f='${Status}' "$package" 2>/dev/null | grep -q '^install ok installed$' || missing_packages+=("$package"); done
if (( ${#missing_packages[@]} )); then
    simulation=$(LC_ALL=C apt-get -s install "${missing_packages[@]}")
    ! grep -q '^Remv ' <<<"$simulation" || fail 'O APT pretende remover pacotes; instalação interrompida.'
    apt-get install -y "${missing_packages[@]}"
fi
php -m | grep -qi '^pdo_mysql$' || fail 'PDO MySQL não está disponível no PHP CLI.'

if (( ! mysql_exists )); then
    stage='repositório oficial MySQL'
    if ! mysql_repo_selected; then
        if dpkg-query -W -f='${db:Status-Abbrev}' mysql-apt-config 2>/dev/null | grep -q '^ii'; then fail 'mysql-apt-config já está instalado sem origem Trixie 8.4 reconhecida; ajuste-o manualmente para preservar sua configuração.'; fi
        temp_dir=$(mktemp -d)
        curl -fsSL --retry 2 --connect-timeout 15 https://dev.mysql.com/get/mysql-apt-config_0.8.40-1_all.deb -o "$temp_dir/mysql-apt-config.deb"
        printf '%s  %s\n' '41a796dd6ea681aef4675d3b0b27924873d4f9777e524facf7693eabdf232e93' "$temp_dir/mysql-apt-config.deb" | sha256sum -c -
        printf '\nNo menu do repositório selecione mysql-8.4-lts (NÃO mysql-cluster) e confirme OK.\n'
        apt-get install -y "$temp_dir/mysql-apt-config.deb"
    fi
    mysql_repo_selected || fail 'O repositório Trixie mysql-8.4-lts não foi selecionado. Corrija com sudo dpkg-reconfigure mysql-apt-config.'
    apt-get update
    apt-cache policy mysql-community-server
    candidate=$(LC_ALL=C apt-cache policy mysql-community-server | awk '/Candidate:/{print $2}')
    [[ $candidate == 8.4.*debian13* ]] || fail 'Candidato MySQL 8.4 para Debian 13 indisponível; verifique as origens e assinaturas APT.'
    apt-cache policy mysql-community-server | grep -q 'repo.mysql.com/apt/debian' || fail 'Origem Oracle não encontrada no APT.'
    stage='instalação do MySQL Community Server'
    simulation=$(LC_ALL=C apt-get -s install mysql-community-server mysql-server)
    ! grep -q '^Remv ' <<<"$simulation" || fail 'O APT pretende remover pacotes; instalação interrompida.'
    printf 'O instalador oficial poderá solicitar uma senha para root. Guarde-a.\n'
    apt-get install -y mysql-community-server mysql-server
fi
stage='serviço MySQL e autenticação administrativa'
systemctl start mysql
systemctl is-active --quiet mysql || fail 'O serviço MySQL não iniciou.'
temp_dir=${temp_dir:-$(mktemp -d)}
admin_config="$temp_dir/admin.cnf"
printf '[client]\nuser=root\nprotocol=socket\n' > "$admin_config"
if ! mysql --defaults-extra-file="$admin_config" --batch --skip-column-names -e 'SELECT 1' >/dev/null 2>&1; then
    printf 'Senha do administrador MySQL root: '; read -r -s root_password; printf '\n'
    [[ $root_password != *$'\n'* && $root_password != *$'\r'* ]] || fail 'Senha contém caractere não suportado.'
    escaped_password=${root_password//\\/\\\\}; escaped_password=${escaped_password//\"/\\\"}
    printf '[client]\nuser=root\nprotocol=socket\npassword="%s"\n' "$escaped_password" > "$admin_config"
    unset root_password escaped_password
    mysql --defaults-extra-file="$admin_config" --batch --skip-column-names -e 'SELECT 1' >/dev/null || fail 'Autenticação administrativa falhou; confirme a senha e execute novamente.'
fi
mysql_admin() { mysql --defaults-extra-file="$admin_config" --batch --skip-column-names "$@"; }
server_version=$(mysql_admin -e 'SELECT VERSION()')
[[ $server_version == 8.4.* && $server_version != *MariaDB* ]] || fail 'O serviço acessado não é MySQL Community 8.4.'
printf 'Servidor: %s\n' "$server_version"
stage='banco e conta da aplicação'
state_dir=/etc/task-manager
db_exists=$(mysql_admin -e "SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME='task_manager'")
account_exists=$(mysql_admin -e "SELECT COUNT(*) FROM mysql.user WHERE User='task_manager_app' AND Host='127.0.0.1'")
if [[ ! -f "$state_dir/project-owned" ]]; then
    [[ $db_exists == 0 && $account_exists == 0 && ! -e "$state_dir" ]] || fail 'Banco task_manager, conta task_manager_app ou /etc/task-manager já existe sem identificação do projeto; nenhum dado será alterado.'
    install -d -o root -g www-data -m 0750 "$state_dir"
    app_password="Aa1!$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')"
    printf "<?php\nreturn ['username' => 'task_manager_app', 'password' => '%s'];\n" "$app_password" > "$state_dir/database.php"
    chown root:www-data "$state_dir/database.php"; chmod 0640 "$state_dir/database.php"
    printf 'Minhas Tarefas IFRN v1\n' > "$state_dir/project-owned"
    chmod 0600 "$state_dir/project-owned"
    unset app_password
fi
[[ -f "$state_dir/database.php" ]] || fail 'Arquivo protegido de configuração ausente; não será criada outra senha automaticamente.'
app_password=$(php -r '$c=require "/etc/task-manager/database.php"; echo $c["password"] ?? "";')
[[ $app_password =~ ^Aa1\![a-f0-9]{48}$ ]] || fail 'Configuração da senha não reconhecida; preserve os dados e verifique manualmente.'
if [[ $db_exists == 1 ]]; then
    table_count=$(mysql_admin -e "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='task_manager'")
    if [[ $table_count == 0 ]]; then
        # Resume creation of an owned database that is still empty.
        mysql_admin < "$project_dir/database/schema.sql"
    else
        valid_columns=$(mysql_admin -e "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='task_manager' AND TABLE_NAME='tasks' AND ((COLUMN_NAME='id' AND DATA_TYPE='int' AND IS_NULLABLE='NO' AND COLUMN_KEY='PRI' AND EXTRA LIKE '%auto_increment%') OR (COLUMN_NAME='title' AND DATA_TYPE='varchar' AND CHARACTER_MAXIMUM_LENGTH=150 AND IS_NULLABLE='NO' AND CHARACTER_SET_NAME='utf8mb4') OR (COLUMN_NAME='completed' AND DATA_TYPE='tinyint' AND IS_NULLABLE='NO' AND COLUMN_DEFAULT='0'))")
        total_columns=$(mysql_admin -e "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='task_manager' AND TABLE_NAME='tasks'")
        [[ $valid_columns == 3 && $total_columns == 3 ]] || fail 'Tabela existente incompatível; não será modificada.'
    fi
else
    mysql_admin < "$project_dir/database/schema.sql"
fi
if [[ $account_exists == 0 ]]; then
    printf "CREATE USER 'task_manager_app'@'127.0.0.1' IDENTIFIED BY '%s';\n" "$app_password" | mysql_admin
fi
printf "GRANT SELECT, INSERT, UPDATE, DELETE ON task_manager.* TO 'task_manager_app'@'127.0.0.1';\n" | mysql_admin
unset app_password
if [[ ! -e "$state_dir/seed-processed" ]]; then
    # Mark before importing so deleted sample rows are never recreated.
    touch "$state_dir/seed-processed"
    mysql_admin < "$project_dir/database/seed.sql"
fi
php -r 'require $argv[1]; $pdo->query("SELECT id, title, completed FROM tasks LIMIT 1");' "$project_dir/src/database.php" || fail 'A conta da aplicação não conseguiu consultar o banco; nenhuma senha será redefinida.'

stage='Apache, PHP-FPM e aplicação'
install -d -o root -g root -m 0755 /var/www/task-manager/public/assets /var/www/task-manager/src
install -o root -g root -m 0644 "$project_dir"/public/{index.php,actions.php} /var/www/task-manager/public/
install -o root -g root -m 0644 "$project_dir/public/assets/style.css" /var/www/task-manager/public/assets/
install -o root -g root -m 0644 "$project_dir/src/database.php" /var/www/task-manager/src/
if [[ -f /etc/apache2/sites-available/task-manager.conf ]] && ! cmp -s "$project_dir/config/apache/task-manager.conf" /etc/apache2/sites-available/task-manager.conf; then
    cp -a /etc/apache2/sites-available/task-manager.conf "/etc/apache2/sites-available/task-manager.conf.bak.$(date +%Y%m%d%H%M%S)"
fi
install -o root -g root -m 0644 "$project_dir/config/apache/task-manager.conf" /etc/apache2/sites-available/task-manager.conf
a2enmod proxy proxy_fcgi >/dev/null
a2ensite task-manager.conf >/dev/null
apache2ctl configtest
systemctl start php8.4-fpm
systemctl is-active --quiet php8.4-fpm || fail 'PHP-FPM não iniciou.'
if systemctl is-active --quiet apache2; then systemctl reload apache2; else systemctl start apache2; fi
systemctl is-active --quiet apache2 || fail 'Apache não iniciou.'
stage='endereço local'
if ! awk 'BEGIN{ok=0} /^[[:space:]]*#/ {next} $1=="127.0.0.1" {for(i=2;i<=NF;i++) if($i=="www.meusistema.local") ok=1} END{exit !ok}' /etc/hosts; then
    cp -a /etc/hosts "/etc/hosts.task-manager.bak.$(date +%Y%m%d%H%M%S)"
    printf '\n127.0.0.1 www.meusistema.local\n' >> /etc/hosts
fi
stage='verificações finais'
getent ahosts www.meusistema.local | grep -q '^127\.0\.0\.1 ' || fail 'O nome não resolveu para 127.0.0.1.'
apache2ctl -S 2>&1 | grep -q 'www.meusistema.local' || fail 'VirtualHost não encontrado.'
response="$temp_dir/response.html"
status_code=$(curl --noproxy '*' --connect-timeout 5 --max-time 15 -sS -o "$response" -w '%{http_code}' http://www.meusistema.local/)
[[ $status_code == 200 ]] && grep -q 'Minhas Tarefas' "$response" && grep -q 'Suas tarefas' "$response" && ! grep -q 'Não foi possível acessar as tarefas' "$response" || fail "Aplicação não respondeu corretamente (HTTP $status_code); verifique Apache e MySQL."
for item in 'Apache2' 'PHP-FPM interpretado pelo Apache' 'PDO MySQL' 'MySQL 8.4' 'Banco e consulta real' 'VirtualHost' 'Endereço local' 'Conexão da aplicação'; do success "$item"; done
printf '\nAcesse: http://www.meusistema.local\n'
