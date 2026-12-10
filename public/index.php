<?php

declare(strict_types=1);

ini_set('display_errors', '0');
session_start();
$_SESSION['csrfToken'] ??= bin2hex(random_bytes(32));

function escapeHtml(string $value): string
{
    return htmlspecialchars($value, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

$flash = $_SESSION['flash'] ?? null;
unset($_SESSION['flash']);
$editingTask = null;
$tasks = [];

try {
    require __DIR__ . '/../src/database.php';

    if (isset($_GET['edit'])) {
        $taskId = filter_var($_GET['edit'], FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]);
        if ($taskId === false) {
            $flash = ['error', 'Identificador inválido.'];
        } else {
            $statement = $pdo->prepare('SELECT id, title, completed FROM tasks WHERE id = ?');
            $statement->execute([$taskId]);
            $editingTask = $statement->fetch();
            if (!$editingTask) {
                $flash = ['error', 'Tarefa não encontrada.'];
            }
        }
    }

    $tasks = $pdo->query('SELECT id, title, completed FROM tasks ORDER BY id DESC')->fetchAll();
} catch (Throwable $error) {
    http_response_code(503);
    error_log('Task Manager: database query failed.');
    $flash = ['error', 'Não foi possível acessar as tarefas. Verifique o serviço de banco de dados.'];
}
?>
<!doctype html>
<html lang="pt-BR">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <title>Minhas Tarefas</title>
    <link rel="stylesheet" href="assets/style.css">
</head>
<body>
<main class="container">
    <header>
        <p class="eyebrow">CONTROLE DE TAREFAS</p>
        <h1>Minhas Tarefas</h1>
        <p>Organize suas atividades em um só lugar.</p>
    </header>

    <?php if ($flash): ?>
        <div class="notice <?= escapeHtml($flash[0]) ?>" role="status"><?= escapeHtml($flash[1]) ?></div>
    <?php endif; ?>

    <section class="card">
        <h2><?= $editingTask ? 'Editar tarefa' : 'Nova tarefa' ?></h2>
        <form action="actions.php" method="post" class="task-form">
            <input type="hidden" name="csrf-token" value="<?= escapeHtml($_SESSION['csrfToken']) ?>">
            <input type="hidden" name="action" value="<?= $editingTask ? 'edit' : 'create' ?>">
            <?php if ($editingTask): ?>
                <input type="hidden" name="task-id" value="<?= (int) $editingTask['id'] ?>">
            <?php endif; ?>
            <label for="task-title">Título</label>
            <input id="task-title" name="title" maxlength="150" required
                   value="<?= escapeHtml((string) ($editingTask['title'] ?? '')) ?>" placeholder="Ex.: Estudar para a prova">
            <label for="task-status">Situação</label>
            <select id="task-status" name="completed">
                <option value="0">Pendente</option>
                <option value="1" <?= ($editingTask && (int) $editingTask['completed'] === 1) ? 'selected' : '' ?>>Concluída</option>
            </select>
            <div class="button-group">
                <button type="submit"><?= $editingTask ? 'Salvar alterações' : 'Adicionar tarefa' ?></button>
                <?php if ($editingTask): ?><a class="cancel-link" href="index.php">Cancelar edição</a><?php endif; ?>
            </div>
        </form>
    </section>

    <section class="card">
        <div class="list-header"><h2>Suas tarefas</h2><span><?= count($tasks) ?> tarefa(s)</span></div>
        <?php if (!$tasks): ?>
            <p class="empty-state">Nenhuma tarefa para mostrar.</p>
        <?php else: ?>
            <ul class="task-list">
                <?php foreach ($tasks as $task): ?>
                    <li class="task-item">
                        <div class="task-details">
                            <span class="task-title"><?= escapeHtml($task['title']) ?></span>
                            <span class="task-status <?= (int) $task['completed'] ? 'completed' : 'pending' ?>">
                                <?= (int) $task['completed'] ? 'Concluída' : 'Pendente' ?>
                            </span>
                        </div>
                        <div class="task-actions">
                            <a href="?edit=<?= (int) $task['id'] ?>">Editar</a>
                            <form action="actions.php" method="post" onsubmit="return confirm('Excluir esta tarefa?')">
                                <input type="hidden" name="csrf-token" value="<?= escapeHtml($_SESSION['csrfToken']) ?>">
                                <input type="hidden" name="action" value="delete">
                                <input type="hidden" name="task-id" value="<?= (int) $task['id'] ?>">
                                <button class="delete-button" type="submit">Excluir</button>
                            </form>
                        </div>
                    </li>
                <?php endforeach; ?>
            </ul>
        <?php endif; ?>
    </section>
</main>
</body>
</html>
