// Usage: node scripts/agent-test-gate.js <results.json> [minPassRate]
// Exit 0 = gate passed, exit 1 = gate failed.
const fs = require('fs');

const file = process.argv[2];
const minRate = Number(process.argv[3] || 0.9);
const DETERMINISTIC = ['topic_assertion', 'actions_assertion'];

const run = JSON.parse(fs.readFileSync(file, 'utf8'));
let total = 0;
let passed = 0;
const hardFailures = [];

for (const tc of run.testCases || []) {
    for (const check of tc.testResults || []) {
        total++;
        if (check.result === 'PASS') {
            passed++;
        } else if (DETERMINISTIC.includes(check.name)) {
            hardFailures.push(`#${tc.testNumber} ${check.name}: expected ${check.expectedValue}, got ${check.actualValue}`);
        }
    }
}

const rate = total === 0 ? 0 : passed / total;
console.log(`Checks passed: ${passed}/${total} (${(rate * 100).toFixed(1)}%), minimum ${(minRate * 100).toFixed(0)}%`);

if (total === 0) {
    console.log('GATE FAILED: no results found');
    process.exit(1);
}
if (hardFailures.length > 0) {
    console.log('GATE FAILED: deterministic checks failed:');
    hardFailures.forEach((f) => console.log('  - ' + f));
    process.exit(1);
}
if (rate < minRate) {
    console.log('GATE FAILED: pass rate below minimum');
    process.exit(1);
}
console.log('GATE PASSED');
