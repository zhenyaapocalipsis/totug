// Temporary loopback-only forward for Google's one-time OAuth callback.
// It carries no database files and closes after 15 minutes or process exit.
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const net=require('node:net');
const {spawn}=require('node:child_process');
const root=path.resolve(__dirname,'../..');
const log=fs.openSync(path.join(__dirname,'private/tunnel.log'),'w');
const child=spawn('C:/Windows/System32/OpenSSH/ssh.exe',[
 '-N','-T','-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','ExitOnForwardFailure=yes',
 '-o','ForwardAgent=no','-o','ServerAliveInterval=20','-o','ServerAliveCountMax=3',
 '-i',path.join(os.homedir(),'.ssh/tyrants_vps'),'-L','127.0.0.1:53682:127.0.0.1:53682','root@129.101.123.70'
],{windowsHide:true,stdio:['ignore',log,log]});
fs.writeFileSync(path.join(__dirname,'private/tunnel.pid'),String(child.pid));
let ready=false;
const polling=setInterval(()=>{
 const socket=net.connect({host:'127.0.0.1',port:53682},()=>{
  socket.destroy();if(!ready){ready=true;console.log('GOOGLE AUTH CALLBACK TUNNEL READY');}
 });
 socket.on('error',()=>socket.destroy());
},1000);
const expiry=setTimeout(()=>child.kill(),15*60*1000);
const stop=()=>{clearInterval(polling);clearTimeout(expiry);child.kill();};
process.on('SIGINT',stop);process.on('SIGTERM',stop);process.on('exit',stop);
child.on('error',error=>{console.error(error.message);stop();process.exitCode=1;});
child.on('exit',code=>{clearInterval(polling);clearTimeout(expiry);fs.closeSync(log);process.exitCode=code||0;});
