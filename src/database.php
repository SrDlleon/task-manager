<?php

declare(strict_types=1);

// The configuration is outside DocumentRoot and readable by the Apache group.
$config = require '/etc/task-manager/database.php';
$pdo = new PDO(
    'mysql:host=127.0.0.1;dbname=task_manager;charset=utf8mb4',
    $config['username'],
    $config['password'],
    [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]
);
