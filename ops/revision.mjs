// Local ZIP builds have no .git metadata. Give the exact inputs a 40-hex revision.
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, statSync } from 'node:fs';
const hash = createHash('sha256');
function visit(path) {
  if (statSync(path).isDirectory()) {
    for (const name of readdirSync(path).sort()) visit(path + '/' + name);
  } else {
    const data = readFileSync(path);
    hash.update(path + '\0' + data.length + '\0').update(data);
  }
}
for (const path of ['Dockerfile','.dockerignore','package.json','package-lock.json','src','public']) visit(path);
console.log(hash.digest('hex').slice(0,40));
