<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('moneybook_transactions', function (Blueprint $table) {
            $table->string('wallet', 100)->default('general');
            $table->json('receipt_items')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('moneybook_transactions', function (Blueprint $table) {
            $table->dropColumn(['wallet', 'receipt_items']);
        });
    }
};
