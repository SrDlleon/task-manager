<?php

declare(strict_types=1);

ini_set('display_errors', '0');
session_start();

function redirectWithMessage(string $type, string $message): never
{
    $_SESSION['flash'] = [$type, $message];
    header('Location: index.php', true, 303);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    exit('Método não permitido.');
}

if (
    !isset($_POST['csrf-token'], $_SESSION['csrfToken'])
    || !is_string($_POST['csrf-token'])
    || !hash_equals($_SESSION['csrfToken'], $_POST['csrf-token'])
) {
    http_response_code(403);
    exit('Solicitação inválida. Atualize a página e tente novamente.');
}

$action = $_POST['action'] ?? '';
if (!is_string($action) || !in_array($action, ['create', 'edit', 'delete'], true)) {
    redirectWithMessage('error', 'Operação inválida.');
}

$taskId = null;
if ($action !== 'create') {
    $taskId = filter_var($_POST['task-id'] ?? null, FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]);
    if (!$taskId) {
        redirectWithMessage('error', 'Identificador inválido.');
    }
}

if ($action !== 'delete') {
    $title = $_POST['title'] ?? '';
    $completed = $_POST['completed'] ?? '';
    if (!is_string($title) || !is_string($completed)) {
        redirectWithMessage('error', 'Dados inválidos.');
    }

    $title = trim($title);
    // Count UTF-8 characters without requiring the mbstring extension.
    $length = preg_match_all('/./us', $title);
    if ($title === '' || $length === false || $length > 150) {
        redirectWithMessage('error', 'Informe um título válido com até 150 caracteres.');
    }
    if (!in_array($completed, ['0', '1'], true)) {
        redirectWithMessage('error', 'Situação inválida.');
    }
}

try {
    require __DIR__ . '/../src/database.php';

    if ($action === 'create') {
        $statement = $pdo->prepare('INSERT INTO tasks (title, completed) VALUES (?, ?)');
        $statement->execute([$title, $completed]);
        redirectWithMessage('success', 'Tarefa cadastrada.');
    }

    $statement = $pdo->prepare('SELECT id FROM tasks WHERE id = ?');
    $statement->execute([$taskId]);
    if (!$statement->fetch()) {
        redirectWithMessage('error', 'Tarefa não encontrada.');
    }

    if ($action === 'edit') {
        $statement = $pdo->prepare('UPDATE tasks SET title = ?, completed = ? WHERE id = ?');
        $statement->execute([$title, $completed, $taskId]);
        redirectWithMessage('success', 'Tarefa atualizada.');
    }

    $statement = $pdo->prepare('DELETE FROM tasks WHERE id = ?');
    $statement->execute([$taskId]);
    redirectWithMessage('success', 'Tarefa excluída.');
} catch (Throwable $error) {
    error_log('Task Manager: database operation failed.');
    redirectWithMessage('error', 'Não foi possível concluir a operação. Verifique o banco de dados.');
}
