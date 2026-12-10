# Minhas Tarefas

Aplicação de gerenciamento de tarefas desenvolvida para a disciplina de Redes e Servidores do IFRN. Oferece operações CRUD e instalação automatizada no Debian.

## Funcionalidades

- Cadastrar, listar, editar e excluir tarefas.
- Marcar tarefas como pendentes ou concluídas.

## Tecnologias

- Apache2, PHP 8.4, PHP-FPM e PDO MySQL.
- MySQL Community Server 8.4 LTS e SQL puro, sem ORM.

## Requisitos

Debian 13 Trixie `amd64`, Apache2 instalado, acesso administrativo e internet. Se o Git não estiver instalado:

```bash
sudo apt update
sudo apt install -y git
```

## Instalação

```bash
git clone https://github.com/SrDlleon/task-manager.git
cd task-manager
sudo bash scripts/install.sh
```

Quando solicitado, selecione `mysql-8.4-lts` e guarde a senha administrativa do MySQL. Acesse [www.meusistema.local](http://www.meusistema.local) no navegador da própria máquina.

## Documentação

- [Instalação manual e problemas comuns](docs/INSTALLATION.md)
- [Comandos de consulta](docs/COMMANDS.md)
- [Testes realizados e pendentes](docs/TESTS.md)
