#!/usr/bin/env bash
# Read-only diagnostics: do not update package indexes or change services.
set -u
section() { printf '\n===== %s =====\n' "$1"; }
section 'Debian e arquitetura'
cat /etc/os-release 2>/dev/null || true
printf 'Arquitetura dpkg: '; dpkg --print-architecture 2>/dev/null || true
printf 'Kernel: '; uname -m
section 'Memória e disco'
free -h 2>/dev/null || true
df -h / /var 2>/dev/null || true
section 'Apache, VirtualHosts e módulos'
apache2 -v 2>/dev/null || echo 'Apache2 não encontrado.'
apache2ctl -S 2>&1 || true
apache2ctl -M 2>&1 || true
section 'PHP e PDO MySQL'
php -v 2>/dev/null || echo 'PHP CLI não encontrado.'
php -m 2>/dev/null | grep -Ei '^(PDO|pdo_mysql|mysqli)$' || echo 'PDO MySQL não detectado no PHP CLI.'
section 'Pacotes de servidores de banco instalados'
dpkg-query -W -f='${db:Status-Abbrev} ${binary:Package} ${Version}\n' '*mysql*server*' '*mariadb*server*' 2>/dev/null | grep '^ii ' || echo 'Nenhum pacote de servidor encontrado.'
command -v mysqld >/dev/null && mysqld --version 2>/dev/null || true
section 'Serviços'
for service in apache2 mysql mariadb php8.4-fpm; do printf '%-14s' "$service"; systemctl is-active "$service" 2>/dev/null || true; done
section 'Portas TCP em uso'
ss -lntp 2>/dev/null || echo 'Não foi possível consultar portas.'
section 'Pacotes: candidatos nos índices APT existentes'
apt-cache policy php-cli php8.4-fpm php-mysql mysql-server mysql-community-server 2>/dev/null || true
section 'Resolução do endereço'
getent ahosts www.meusistema.local 2>/dev/null || echo 'Endereço não resolvido.'
printf '\nDiagnóstico concluído. Os índices APT não foram atualizados.\n'
