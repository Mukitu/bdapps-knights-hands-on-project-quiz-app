<?php
/**
 * POST /unsubscribe.php
 *
 * Proxies the official BDApps `POST /subscription/send` operation with
 * `action=0`. A successful operator response must leave the client with
 * `subscriptionStatus=UNREGISTERED`, which immediately revokes dashboard
 * access through the Flutter router gate.
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

function jsonResponse(array $payload, int $status = 200): void
{
    http_response_code($status);
    echo json_encode($payload, JSON_UNESCAPED_SLASHES);
    exit;
}

$rawBody = file_get_contents('php://input');
$jsonBody = $rawBody !== '' ? json_decode($rawBody, true) : [];
$jsonBody = is_array($jsonBody) ? $jsonBody : [];
$input = array_merge($_POST, $jsonBody);

$rawSubscriber = trim((string)($input['subscriberId'] ?? ''));
$rawMobile = trim((string)($input['user_mobile'] ?? ''));

if ($rawSubscriber !== '' && stripos($rawSubscriber, 'tel:') === 0) {
    $subscriberId = $rawSubscriber;
} else {
    $candidate = $rawSubscriber !== '' ? $rawSubscriber : $rawMobile;
    $digits = preg_replace('/\D+/', '', $candidate);
    if (strpos($digits, '880') === 0 && strlen($digits) === 13) {
        $digits = '0' . substr($digits, 3);
    } elseif (strpos($digits, '88') === 0 && strlen($digits) === 12) {
        $digits = '0' . substr($digits, 2);
    }

    if (!preg_match('/^01[3-9][0-9]{8}$/', $digits)) {
        jsonResponse([
            'success' => false,
            'subscriptionStatus' => 'UNKNOWN',
            'isSubscribed' => false,
            'statusCode' => 'E1317',
            'statusDetail' => 'Invalid mobile number format',
            'version' => '1.0',
            'subscriberId' => $candidate !== '' ? $candidate : null,
            'action' => '0',
        ], 422);
    }
    $subscriberId = 'tel:88' . $digits;
}

$appId = 'APP_139081';
$password = '6ca29fdacbd5bad5fdf2e680e070c6a5';
$requestData = [
    'applicationId' => $appId,
    'password' => $password,
    'subscriberId' => $subscriberId,
    'version' => '1.0',
    'action' => '0',
];
$requestJson = json_encode($requestData);

$ch = curl_init('https://developer.bdapps.com/subscription/send');
if ($ch === false) {
    jsonResponse([
        'success' => false,
        'subscriptionStatus' => 'UNKNOWN',
        'isSubscribed' => false,
        'statusCode' => 'HTTP_500',
        'statusDetail' => 'Unable to initialize BDApps connection',
        'version' => '1.0',
        'subscriberId' => $subscriberId,
        'action' => '0',
    ], 502);
}

curl_setopt_array($ch, [
    CURLOPT_POST => true,
    CURLOPT_POSTFIELDS => $requestJson,
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_CONNECTTIMEOUT => 10,
    CURLOPT_TIMEOUT => 30,
    CURLOPT_SSL_VERIFYPEER => true,
    CURLOPT_SSL_VERIFYHOST => 2,
    CURLOPT_HTTPHEADER => [
        'Content-Type: application/json;charset=utf-8',
        'Accept: application/json;charset=utf-8',
        'Content-Length: ' . strlen($requestJson),
    ],
]);

$responseJson = curl_exec($ch);
$curlError = curl_error($ch);
$httpCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
curl_close($ch);

@file_put_contents(
    'unsubscribe_response.log',
    '[' . date('Y-m-d H:i:s') . '] action=0 HTTP=' . $httpCode
        . ' subscriber=' . $subscriberId . ' body=' . (string)$responseJson . PHP_EOL,
    FILE_APPEND
);

if ($responseJson === false) {
    jsonResponse([
        'success' => false,
        'subscriptionStatus' => 'UNKNOWN',
        'isSubscribed' => false,
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps connection failed: ' . $curlError,
        'version' => '1.0',
        'subscriberId' => $subscriberId,
        'action' => '0',
    ], 502);
}

$response = json_decode($responseJson, true);
if (!is_array($response)) {
    jsonResponse([
        'success' => false,
        'subscriptionStatus' => 'UNKNOWN',
        'isSubscribed' => false,
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps returned an invalid response',
        'version' => '1.0',
        'subscriberId' => $subscriberId,
        'action' => '0',
    ], 502);
}

$statusCode = strtoupper((string)($response['statusCode'] ?? ''));
$subscriptionStatus = strtoupper((string)($response['subscriptionStatus'] ?? 'UNKNOWN'));
$detailLower = strtolower((string)($response['statusDetail'] ?? ''));

// S1000 is the normal success response. Older operator builds may answer
// E1951 + "already UnRegistered"; that is also an authoritative inactive
// verdict. We never convert any other failure into success.
$success = $statusCode === 'S1000'
    || $subscriptionStatus === 'UNREGISTERED'
    || ($statusCode === 'E1951' && str_contains($detailLower, 'unregistered'));

jsonResponse([
    'success' => $success,
    'subscriptionStatus' => $success ? 'UNREGISTERED' : $subscriptionStatus,
    'isSubscribed' => false,
    'statusCode' => $response['statusCode'] ?? null,
    'statusDetail' => $response['statusDetail'] ?? null,
    'version' => $response['version'] ?? '1.0',
    'subscriberId' => $subscriberId,
    'action' => '0',
]);
