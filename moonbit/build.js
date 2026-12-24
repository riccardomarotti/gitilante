// Prebuild script: resolves GTK4, libadwaita and GtkSourceView 5 compiler and
// linker flags through pkg-config and hands them to the build system.
const { execSync } = require('child_process');

function pkgConfig(pkg, flag) {
  return execSync(`pkg-config ${flag} ${pkg}`, { encoding: 'utf8' }).trim();
}

const packages = ['gtk4', 'libadwaita-1', 'gtksourceview-5'];
let cflags = [];
let libs = [];
for (const pkg of packages) {
  cflags.push(pkgConfig(pkg, '--cflags'));
  libs.push(pkgConfig(pkg, '--libs-only-other'));
  libs.push(pkgConfig(pkg, '--libs-only-l'));
}

const output = {
  vars: { GITILANTE_CC_FLAGS: cflags.join(' ') },
  link_configs: [
    { package: 'ric/gitilante/ffi', link_flags: libs.join(' ') },
  ],
};

console.log(JSON.stringify(output));