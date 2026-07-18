<?php
/**
 * POST /send_otp.php
 *
 * Proxies the official BDApps `POST /otp/request` contract. On success
 * the operator replies with `referenceNo` which the Flutter client must
 * pass straight back to `verify_otp.php`.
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

$rawMobile = trim((string)($input['user_mobile'] ?? ''));
$digits = preg_replace('/\D+/', '', $rawMobile);

if (strpos($digits, '880') === 0 && strlen($digits) === 13) {
    $digits = '0' . substr($digits, 3);
} elseif (strpos($digits, '88') === 0 && strlen($digits) === 12) {
    $digits = '0' . substr($digits, 2);
}

if (!preg_match('/^01[3-9][0-9]{8}$/', $digits)) {
    jsonResponse([
        'success' => false,
        'referenceNo' => null,
        'statusCode' => 'E1317',
        'statusDetail' => 'Invalid mobile number format',
        'version' => '1.0',
        'subscriberId' => null,
    ], 422);
}

$subscriberId = 'tel:88' . $digits;

$appId = 'APP_139081';
$password = '6ca29fdacbd5bad5fdf2e680e070c6a5';

$requestData = [
    'applicationId' => $appId,
    'password' => $password,
    'subscriberId' => $subscriberId,
    'applicationHash' => 'QuizAppBD',
    'version' => '1.0',
    'applicationMetaData' => [
        'client' => 'MOBILEAPP',
        'device' => 'Android',
        'os' => 'Android',
        'appCode' => 'https://play.google.com/store/apps/details?id=lk.quizappbd',
    ],
];
$requestJson = json_encode($requestData);

@file_put_contents('otp_request.log', '[' . date('Y-m-d H:i:s') . '] ' . $subscriberId . PHP_EOL, FILE_APPEND);

$ch = curl_init('https://developer.bdapps.com/subscription/otp/request');
if ($ch === false) {
    jsonResponse([
        'success' => false,
        'referenceNo' => null,
        'statusCode' => 'HTTP_500',
        'statusDetail' => 'Unable to initialize BDApps connection',
        'version' => '1.0',
        'subscriberId' => $subscriberId,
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
    'otp_response.log',
    '[' . date('Y-m-d H:i:s') . '] HTTP=' . $httpCode . ' '
        . (string)$responseJson . PHP_EOL,
    FILE_APPEND
);

if ($responseJson === false) {
    jsonResponse([
        'success' => false,
        'referenceNo' => null,
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps connection failed: ' . $curlError,
        'version' => '1.0',
        'subscriberId' => $subscriberId,
    ], 502);
}

$response = json_decode($responseJson, true);
if (!is_array($response)) {
    jsonResponse([
        'success' => false,
        'referenceNo' => null,
        'statusCode' => 'HTTP_' . ($httpCode ?: 502),
        'statusDetail' => 'BDApps returned an invalid response',
        'version' => '1.0',
        'subscriberId' => $subscriberId,
    ], 502);
}

$referenceNo = trim((string)($response['referenceNo'] ?? ''));
$statusCode = (string)($response['statusCode'] ?? '');
$statusDetail = (string)($response['statusDetail'] ?? '');
$version = (string)($response['version'] ?? '1.0');

if ($referenceNo !== '') {
    jsonResponse([
        'success' => true,
        'referenceNo' => $referenceNo,
        'statusCode' => $statusCode ?: 'S1000',
        'statusDetail' => $statusDetail,
        'version' => $version,
        'subscriberId' => $subscriberId,
    ]);
}

// No referenceNo → the operator refused. Surface its exact code so the
// Flutter provider can route the E1351 / E1853 / E1856 branches correctly.
jsonResponse([
    'success' => false,
    'referenceNo' => null,
    'statusCode' => $statusCode ?: 'E1857',
    'statusDetail' => $statusDetail !== '' ? $statusDetail : 'OTP reference not returned',
    'version' => $version,
    'subscriberId' => $subscriberId,
], 200);
