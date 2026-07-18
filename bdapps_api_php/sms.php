<?php
/**
 * POST /sms.php
 *
 * Inbound SMS receiver — bdapps operator posts MO (mobile-originated)
 * SMS messages here. Built on top of the SDK in sdk_file.php
 * (SMSSender / SMSReceiver classes).
 *
 * Production credentials (Quiz App BD · APP_139081) are loaded here.
 * Note: The Flutter client does NOT call this endpoint — it is hit
 * directly by the operator gateway when a subscriber sends an SMS.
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
$serverURL  = 'https://api.dialog.lk/sms/send';

// 1) Receive inbound SMS
try {
    $receiver = new SMSReceiver();
} catch (Throwable $e) {
    @file_put_contents(
        'sms_inbound_errors.log',
        '[' . date('Y-m-d H:i:s') . '] SMSReceiver init failed: ' . $e->getMessage() . PHP_EOL,
        FILE_APPEND
    );
    echo json_encode([
        'statusCode'   => 'E1312',
        'statusDetail' => 'Invalid inbound SMS payload',
    ]);
    exit;
}

$sourceAddress  = $receiver->getAddress();
$message        = $receiver->getMessage();
$requestId      = $receiver->getRequestId();
$applicationId  = $receiver->getApplicationId();
$encoding       = $receiver->getEncoding();
$version        = $receiver->getVersion();

// 2) Persist the inbound SMS for the quiz engine to consume later.
//    (Simple append-only log so we can audit inbound traffic.)
$logLine = sprintf(
    "[%s] from=%s req=%s app=%s msg=%s\n",
    date('Y-m-d H:i:s'),
    $sourceAddress,
    $requestId,
    $applicationId,
    str_replace(["\n", "\r"], ' ', $message)
);
@file_put_contents('sms_inbound.log', $logLine, FILE_APPEND);

// 3) Decide whether to reply. For Quiz App BD the operator manages
//    subscription activation, so we just acknowledge inbound messages.
//    If a future flow needs auto-replies, build an SMSSender here:

$sender = new SMSSender($serverURL, $appId, $password);
// Example reply (commented out — uncomment when needed):
// try {
//     $sender->sms("Thanks for messaging Quiz App BD!", $sourceAddress);
// } catch (SMSServiceException $e) {
//     @file_put_contents(
//         'sms_outbound_errors.log',
//         '[' . date('Y-m-d H:i:s') . '] ' . $e->getErrorCode() . ' ' . $e->getErrorMessage() . PHP_EOL,
//         FILE_APPEND
//     );
// }

// 4) Acknowledge to the operator (already sent by SMSReceiver constructor,
//    but we re-emit for clarity in case a proxy strips the body).
echo json_encode([
    'statusCode'   => 'S1000',
    'statusDetail' => 'Process completed successfully.',
]);