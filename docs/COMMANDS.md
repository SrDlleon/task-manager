# Consulta rápida

## Instalação

```bash
git clone https://github.com/SrDlleon/task-manager.git
cd task-manager
sudo bash scripts/install.sh
```

No menu MySQL, selecione `mysql-8.4-lts`. Acesse http://www.meusistema.local.

## Apache e PHP-FPM

```bash
sudo systemctl status apache2 php8.4-fpm
sudo apache2ctl configtest
sudo apache2ctl -S
sudo systemctl reload apache2
php -v
php -m | grep -i pdo
```

## MySQL

Use `sudo mysql` para autenticação por socket ou `mysql -u root -p` para senha:

```sql
SHOW DATABASES;
USE task_manager;
DESCRIBE tasks;
SELECT * FROM tasks;
INSERT INTO tasks (title, completed) VALUES ('Teste SQL único IFRN', 0);
UPDATE tasks SET title = 'Teste SQL único IFRN editado', completed = 1
  WHERE title = 'Teste SQL único IFRN';
DELETE FROM tasks WHERE title = 'Teste SQL único IFRN editado';
```

Confirme que o título identifica apenas o registro de teste antes de alterar ou excluir. Para sair, use `QUIT;`.

## Rede local e logs

```bash
sudo ss -lntp
getent ahosts www.meusistema.local
curl --noproxy '*' -i http://www.meusistema.local
sudo tail -n 50 /var/log/apache2/task-manager-error.log
sudo journalctl -u mysql -n 50 --no-pager
```

## Diagnóstico

```bash
bash scripts/diagnose.sh
sudo systemctl status mysql
```
