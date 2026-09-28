import { findWalletIntegrityProblems } from '../src/server/payment.service';

async function main(): Promise<void> {
  const problems = await findWalletIntegrityProblems();

  if (problems.length === 0) {
    console.log('Semua saldo dompet konsisten dengan ledger.');
    return;
  }

  console.error(`Ditemukan ${problems.length} dompet tidak konsisten:`);
  for (const problem of problems) {
    console.error(
      `- dompet ${problem.wallet_id} (${problem.name}): saldo ${problem.balance}, ledger ${problem.ledger_sum}, selisih ${problem.difference}`,
    );
  }

  process.exit(1);
}

main().catch((error: unknown) => {
  console.error('Pemeriksaan dompet gagal dijalankan:', error);
  process.exit(1);
});
