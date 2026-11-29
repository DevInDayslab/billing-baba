/** The page behind the "upload a big file" link. No data of the owner is in it; the token stays in the address. */
export const UPLOAD_PAGE = `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Billing Baba Drive upload</title>
<style>
body{font-family:system-ui,sans-serif;margin:0;padding:24px;background:#f6f7f9;color:#1a1a1a}
.card{max-width:440px;margin:0 auto;background:#fff;border-radius:14px;padding:24px;box-shadow:0 1px 6px rgba(0,0,0,.08)}
h2{margin:0 0 6px}p{color:#555;margin:6px 0 18px}
input[type=file]{width:100%;margin-bottom:16px}
button{width:100%;padding:14px;border:0;border-radius:10px;background:#1f7a4d;color:#fff;font-size:16px}
button:disabled{opacity:.5}
progress{width:100%;height:14px;margin-top:16px;display:none}
#msg{margin-top:14px;font-size:15px}
</style></head><body><div class="card">
<h2>Billing Baba Drive</h2>
<p>Choose a file of any size. When it is saved you will get a message on WhatsApp.</p>
<input id="f" type="file">
<button id="go" disabled>Upload</button>
<progress id="p" max="100" value="0"></progress>
<div id="msg"></div></div>
<script>
var f=document.getElementById('f'),go=document.getElementById('go'),p=document.getElementById('p'),m=document.getElementById('msg');
f.onchange=function(){go.disabled=!f.files.length};
go.onclick=function(){
  var file=f.files[0];if(!file)return;
  go.disabled=true;f.disabled=true;p.style.display='block';m.textContent='Uploading... keep this page open.';
  var x=new XMLHttpRequest();
  var token=location.pathname.split('/').pop();
  x.open('PUT','/'+location.pathname.split('/').slice(1,-2).join('/')+'/upload/'+token+'?name='+encodeURIComponent(file.name)+'&type='+encodeURIComponent(file.type||'application/octet-stream'));
  x.upload.onprogress=function(e){if(e.lengthComputable)p.value=Math.round(e.loaded/e.total*100)};
  x.onload=function(){
    var r={};try{r=JSON.parse(x.responseText)}catch(e){}
    if(x.status===200){m.textContent='Saved: '+(r.title||file.name)+'. Check WhatsApp.';}
    else{m.textContent=r.error||'Upload failed. Please try again.';go.disabled=false;f.disabled=false;}
  };
  x.onerror=function(){m.textContent='Connection lost. Please try again.';go.disabled=false;f.disabled=false};
  x.send(file);
};
</script></body></html>`;
