<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Validator;

class SyncController extends Controller
{
    public function push(Request $request): JsonResponse
    {
        $data = $request->validate([
            'operations' => ['required', 'array', 'min:1', 'max:50'],
            'operations.*.operation_id' => ['required', 'uuid', 'distinct'],
            'operations.*.entry_id' => ['required', 'string', 'max:100'],
            'operations.*.action' => ['required', 'in:upsert,delete'],
            'operations.*.payload' => ['nullable', 'array'],
        ]);

        $userId = $request->user()->id;
        $accepted = [];

        DB::transaction(function () use ($data, $userId, &$accepted) {
            // Serialize sync requests belonging to the same user.
            DB::table('users')
                ->where('id', $userId)
                ->lockForUpdate()
                ->first();

            foreach ($data['operations'] as $operation) {
                $operationId = $operation['operation_id'];
                $entryId = $operation['entry_id'];
                $action = $operation['action'];

                $processed = DB::table('sync_operations')
                    ->where('user_id', $userId)
                    ->where('operation_id', $operationId)
                    ->exists();

                if ($processed) {
                    $accepted[] = $operationId;
                    continue;
                }

                if ($action === 'upsert') {
                    $payload = $operation['payload'] ?? [];

                    $entry = Validator::make($payload, [
                        'id' => ['required', 'string', 'max:100'],
                        'kind' => ['required', 'in:income,expense'],
                        'amount' => ['required', 'integer', 'min:1', 'max:9000000000000'],
                        'category' => ['required', 'string', 'max:255'],
                        'date' => ['required', 'date', 'max:40'],
                        'note' => ['nullable', 'string'],
                        'merchant' => ['nullable', 'string', 'max:255'],
                        'receipt_hash' => ['nullable', 'string', 'max:255'],
                        'wallet' => ['nullable', 'string', 'max:100'],
                        'receipt_items' => ['nullable', 'array', 'max:100'],
                        'receipt_items.*.label' => ['required_with:receipt_items', 'string', 'max:100'],
                        'receipt_items.*.quantity' => ['required_with:receipt_items', 'integer', 'min:1', 'max:999'],
                        'receipt_items.*.unit_price' => ['required_with:receipt_items', 'integer', 'min:1', 'max:9000000000000'],
                    ])->validate();

                    if ($entry['id'] !== $entryId) {
                        abort(422, 'ID transaksi tidak cocok.');
                    }

                    $values = [
                        'kind' => $entry['kind'],
                        'amount' => $entry['amount'],
                        'category' => $entry['category'],
                        'date' => $entry['date'],
                        'note' => $entry['note'] ?? '',
                        'merchant' => $entry['merchant'] ?? '',
                        'receipt_hash' => $entry['receipt_hash'] ?? null,
                        'wallet' => $entry['wallet'] ?? 'general',
                        'receipt_items' => isset($entry['receipt_items'])
                            ? json_encode($entry['receipt_items'])
                            : null,
                        'deleted_at' => null,
                        'updated_at' => now(),
                    ];

                    DB::table('moneybook_transactions')->updateOrInsert(
                        [
                            'user_id' => $userId,
                            'entry_id' => $entryId,
                        ],
                        $values + ['created_at' => now()]
                    );
                } else {
                    DB::table('moneybook_transactions')
                        ->where('user_id', $userId)
                        ->where('entry_id', $entryId)
                        ->update([
                            'deleted_at' => now(),
                            'updated_at' => now(),
                        ]);
                }

                DB::table('sync_operations')->insert([
                    'user_id' => $userId,
                    'operation_id' => $operationId,
                    'entry_id' => $entryId,
                    'action' => $action,
                    'processed_at' => now(),
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);

                $accepted[] = $operationId;
            }
        }, 3);

        return response()->json([
            'message' => 'Sinkronisasi berhasil',
            'accepted_operation_ids' => $accepted,
            'count' => count($accepted),
        ]);
    }
}
