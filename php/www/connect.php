<?php
// Paramètres de connexion lus depuis les variables d'environnement
// (Docker Compose / Kubernetes), avec les valeurs d'origine par défaut.
$host = getenv('DB_HOST') ?: "db";
$username = getenv('DB_USER') ?: "root";
$password = getenv('DB_PASSWORD') ?: "root";
$db = getenv('DB_NAME') ?: "gestion_produits";

// Connexion avec pdo mysql
$db = new PDO("mysql:host=$host;dbname=$db", $username, $password);
$db->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
$db->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);
?>
