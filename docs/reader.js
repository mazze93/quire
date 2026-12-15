"use strict";
const byId = name => document.getElementById(name);
const [book,slider,edition,fork,chapters,page,draft,actions,save,reset,source,statusLine,proof,readout] =
  "book slider edition fork chapters page draft actions save reset source status proof readout".split(" ").map(byId);
let data, original, parts, current, editing = false;
function element(tag,text,parent) {
  const el = document.createElement(tag);
  el.textContent = text;
  parent.append(el);
  return el;
}
function title(part) {
  return part.startsWith("---") ? "Report settings" : part.split("\n")[0].replace(/^# /,"") || "Untitled";
}
function readChapter(n) {
  current = n;
  chapters.replaceChildren();
  element("small","Contents",chapters);
  parts.forEach((part,i)=>{
    const b = element("button",title(part),chapters);
    if (i===n) b.className="active";
    b.onclick=()=>readChapter(i);
  });
  readout.textContent = (editing?"Working copy":"Chapter")+"  /  "+(n+1)+" of "+parts.length;
  draft.hidden = actions.hidden = !editing;
  page.hidden = editing;
  draft.value = parts[n];
  if (editing) return;
  page.replaceChildren();
  element("h2",title(parts[n]),page);
  for (const block of parts[n].split("\n").slice(1).join("\n").trim().split(/\n\n+/)) {
    if (block.startsWith("|")) {
      const table = element("table","",page);
      block.split("\n").forEach((row,i)=>{
        if (i===1) return;
        const tr = element("tr","",table);
        for (const cell of row.split("|").slice(1,-1)) element(i?"td":"th",cell.trim(),tr);
      });
    } else element(block.startsWith("~~~")?"pre":"p",block,page);
  }
}
async function loadEdition() {
  const history = book.value==="history";
  original = history ? data.history[+slider.value] : data.example;
  const selected = original;
  parts = original.parts.slice();
  slider.disabled = !history;
  edition.textContent = history ? "Revision "+(+slider.value+1)+" / "+data.history.length : "Teaching case · synthetic data";
  source.href="https://github.com/mazze93/quire/blob/"+original.rev+"/"+original.path;
  source.textContent="View source · "+original.rev.slice(0,8)+" ↗";
  proof.textContent="Original SHA-256 · "+original.sha256;
  statusLine.textContent="Checking original…";
  fork.disabled=true;
  readChapter(history ? parts.length-1 : 1);
  const hash = await crypto.subtle.digest("SHA-256",new TextEncoder().encode(parts.join("")));
  if (selected!==original) return;
  const valid = Array.from(new Uint8Array(hash),x=>x.toString(16).padStart(2,"0")).join("")===original.sha256;
  statusLine.textContent=valid?"Original digest matches":"Digest mismatch";
  fork.disabled=!valid;
}
draft.oninput=()=>{parts[current]=draft.value;statusLine.textContent="Edited locally · download to keep";};
fork.onclick=()=>{
  editing=true;
  book.disabled=slider.disabled=fork.disabled=true;
  statusLine.textContent="Local copy · download to keep";
  readChapter(current);
  draft.focus();
};
reset.onclick=()=>{
  if (!confirm("Discard your local edits?")) return;
  editing=book.disabled=false;
  loadEdition();
};
save.onclick=()=>{
  const file=document.createElement("a");
  const text=parts.reduce((a,b)=>a+(a&&!a.endsWith("\n")&&b?"\n\n":"")+b,"");
  file.href=URL.createObjectURL(new Blob([text],{type:"text/markdown"}));
  file.download="Quire-"+original.rev.slice(0,8)+".md";
  file.click();
  setTimeout(()=>URL.revokeObjectURL(file.href),1000);
};
fetch("editions.json").then(r=>r.json()).then(value=>{
  data=value;
  slider.max=slider.value=String(data.history.length-1);
  slider.value=slider.max;
  slider.oninput=book.onchange=loadEdition;
  return loadEdition();
}).catch(()=>{statusLine.textContent="Unable to verify this edition. See source.";});
