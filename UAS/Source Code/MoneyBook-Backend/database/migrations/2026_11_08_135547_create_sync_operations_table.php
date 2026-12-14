
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('sync_operations', function (Blueprint $table) {
            $table->id();

            $table->foreignId('user_id')
                ->constrained()
                ->cascadeOnDelete();

            $table->uuid('operation_id');
            $table->string('entry_id', 100);

            $table->enum('action', [
                'upsert',
                'delete'
            ]);

            $table->timestamp('processed_at')
                ->useCurrent();

            $table->timestamps();

            $table->unique([
                'user_id',
                'operation_id'
            ]);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('sync_operations');
    }
};
