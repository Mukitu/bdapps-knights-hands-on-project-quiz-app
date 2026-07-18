<?php
/**
 * POST /ussd.php
 *
 * Inbound USSD receiver — bdapps operator posts MO (mobile-originated)
 * USSD requests here. Built on top of the SDK in sdk_file.php
 * (UssdReceiver / UssdSender classes).
 *
 * Production credentials (Quiz App BD · APP_139081) are loaded here.
 * Note: Quiz App BD uses the modern OTP-based subscription flow (handled
 * by subscribe.php / send_otp.php / verify_otp.php). The USSD endpoint
 * is kept for backwards compatibility with any operator fallback flow.
 */

header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: POST, GET, OPTIONS");
header("Access-Control-Allow-Headers: Content-Type");
header('Content-Type: application/json; charset=utf-8');

if ($_SERVER['REQUEST_METHOD'] == 'OPTIONS') {
    http_response_code(200);
    exit();
}

ini_set('display_errors', '0');
error_reporting(E_ALL & ~E_DEPRECATED & ~E_USER_DEPRECATED);

require_once __DIR__ . '/sdk_file.php';

// Production credentials (Quiz App BD · APP_139081)
$appId      = 'APP_139081';
$password   = '6ca29fdacbd5bad5fdf2e680e070c6a5';
$serverURL  = 'https://api.dialog.lk/ussd/send';

// 1) Receive inbound USSD request
try {
    $receiver = new UssdReceiver();
} catch (Throwable $e) {
    @file_put_contents(
        'ussd_inbound_errors.log',
        '[' . date('Y-m-d H:i:s') . '] UssdReceiver init failed: ' . $e->getMessage() . PHP_EOL,
        FILE_APPEND
    );
    echo json_encode([
        'statusCode'   => 'E1312',
        'statusDetail' => 'Invalid inbound USSD payload',
    ]);
    exit;
}

$sessionId       = $receiver->getSessionId();
$ussdOperation   = $receiver->getUssdOperation();
$sourceAddress   = $receiver->getAddress();
$message         = $receiver->getMessage();
$applicationId   = $receiver->getApplicationId();
$encoding        = $receiver->getEncoding();
$version         = $receiver->getVersion();

// 2) Persist the inbound USSD for the quiz engine to audit.
$logLine = sprintf(
    "[%s] session=%s op=%s from=%s msg=%s\n",
    date('Y-m-d H:i:s'),
    $sessionId,
    $ussdOperation,
    $sourceAddress,
    str_replace(["\n", "\r"], ' ', $message)
);
@file_put_contents('ussd_inbound.log', $logLine, FILE_APPEND);

// 3) Default friendly menu / acknowledgement.
$sender = new UssdSender($serverURL, $appId, $password);

$reply = "Welcome to Quiz App BD!\n"
       . "1. Subscribe\n"
       . "2. Unsubscribe\n"
       . "3. Help\n";

// 4) Forward the reply to the operator. 'mo-cont' continues the
//    session until the subscriber hangs up; 'mt-fin' ends it.
try {
    $resp = $sender->ussd($sessionId, $reply, $sourceAddress, 'mo-cont');
} catch (Throwable $e) {
    @file_put_contents(
        'ussd_outbound_errors.log',
        '[' . date('Y-m-d H:i:s') . '] ' . $e->getMessage() . PHP_EOL,
        FILE_APPEND
    );
    echo json_encode([
        'statusCode'   => 'E1325',
        'statusDetail' => 'Failed to send USSD reply',
    ]);
    exit;
}

echo json_encode([
    'statusCode'   => 'S1000',
    'statusDetail' => 'Process completed successfully.',
    'sessionId'    => $sessionId,
    'reply'        => $reply,
    'rawResponse'  => $resp['body'] ?? null,
]);