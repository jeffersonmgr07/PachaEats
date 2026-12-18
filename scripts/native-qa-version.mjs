// One version per workflow run across all four roles. Reserve 1 for legacy builds.
export function qaVersion(gradle, runNumber) {
  if (!/^[1-9]\d*$/.test(runNumber) || Number(runNumber) >= 2100000000)
    throw Error('Invalid QA run number');
  const pattern = /^([ \t]*versionCode[ \t]+)\d+([ \t]*\r?)$/gm;
  if (gradle.match(pattern)?.length !== 1) throw Error('Expected one numeric versionCode');
  return gradle.replace(pattern, (_,prefix,suffix)=>prefix+(Number(runNumber)+1)+suffix);
}
