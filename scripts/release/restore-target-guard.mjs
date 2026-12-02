export const RESTORE04={name:'smartwms-release-restore-04',volume:'smartwms-release-restore-04-data',database:'wms_restore_04',image:'postgres:17.12',
  sqlHash:'4555963423be3f9d1c34d786f778d113176134b3da7c1c52e13b45c62ecf5f3d',
  archiveHash:'3cd4f045fdf6ef9a5a9ca48d81992f6ba883a01efaa6235c4a222005f6d9c8e8',
  schemaHash:'30af1d906ec257405e114e0440a490dc261842d9e5cc279d8628b38b261fc0a6'};
const fail=()=>{throw Error('Offline recovery target rejected');};
const hostPath=value=>value.replaceAll('\\','/').toLowerCase()
  .replace(/^\/run\/desktop\/mnt\/host\/([a-z])\//,'/$1/').replace(/^\/host_mnt\/([a-z])\//,'/$1/')
  .replace(/^([a-z]):\//,'/$1/');
export function assertRestore04Approval(flag,hashes){
  if(flag!==RESTORE04.sqlHash||hashes.sql!==RESTORE04.sqlHash||hashes.archive!==RESTORE04.archiveHash||hashes.schema!==RESTORE04.schemaHash)fail();
}
export function assertRestore04Container(c,id,backup){
  if(!id||c.Id!==id||c.Name!=='/'+RESTORE04.name||c.Config.Image!==RESTORE04.image||
    c.Config.Labels?.['codex.task']!=='final-release-04-restore'||c.HostConfig.NetworkMode!=='none'||
    Object.keys(c.HostConfig.PortBindings??{}).length||Object.values(c.NetworkSettings.Ports??{}).some(v=>v!==null)||
    !c.Config.Env.includes('POSTGRES_DB='+RESTORE04.database)||c.Config.Env.some(v=>/^POSTGRES_PASSWORD=/.test(v)))fail();
  if(c.Mounts.length!==2||!c.Mounts.some(m=>m.Type==='volume'&&m.Name===RESTORE04.volume&&m.Destination==='/var/lib/postgresql/data')||
    !c.Mounts.some(m=>m.Type==='bind'&&hostPath(m.Source)===hostPath(backup)&&m.Destination==='/review'&&m.RW===false))fail();
}
