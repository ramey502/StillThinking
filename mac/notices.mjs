// Collect the license texts from the exact Cargo registry packages used on this Mac.
import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';

const target = execFileSync('rustc', ['-vV'], {encoding:'utf8'}).match(/^host: (.+)$/m)[1];
const {packages} = JSON.parse(execFileSync('cargo', ['metadata','--locked','--offline',
  '--manifest-path','core/Cargo.toml','--format-version','1','--filter-platform',target],
  {encoding:'utf8',maxBuffer:16*1024*1024}));
const text = packages.filter(p => p.source).map(p => {
  const dir = dirname(p.manifest_path);
  const files = readdirSync(dir).filter(f => /^(LICEN[CS]E|COPYING|NOTICE)/i.test(f));
  if (!files.length) throw new Error('Missing license for ' + p.name);
  return [p.name + ' ' + p.version + ' (' + p.license + ')', ...files.map(file =>
    readFileSync(join(dir,file),'utf8'))].join('\n\n');
});
writeFileSync(process.argv[2],text.join('\n\n-----------------------------------\n\n'));
console.log('Bundled license texts for ' + text.length + ' packages');
