
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('moneybook_transactions', function (Blueprint $table) {
            $table->id();

            $table->foreignId('user_id')
                ->constrained()
                ->cascadeOnDelete();

            $table->string('entry_id', 100);
            $table->enum('kind', ['income', 'expense']);
            $table->unsignedBigInteger('amount');
            $table->string('category');
            $table->string('date', 40);
            $table->text('note')->nullable();
            $table->string('merchant')->nullable();
            $table->string('receipt_hash')->nullable();

            $table->timestamps();
            $table->softDeletes();

            $table->unique(['user_id', 'entry_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('moneybook_transactions');
    }
};
