<?php
// Page technique : version de l'application et nom du conteneur/pod
// qui a servi la requête (utile pour vérifier le load balancing).
header('Content-Type: application/json');
echo json_encode([
    'application' => 'gestion-produits',
    'version'     => getenv('APP_VERSION') ?: 'dev',
    'hostname'    => gethostname(),
]), "\n";
