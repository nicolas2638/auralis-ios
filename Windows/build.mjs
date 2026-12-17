import {readFileSync as read, writeFileSync as write,existsSync} from "node:fs";
import {Script} from "node:vm";
const root=existsSync("Auralis/Library.txt")?"":"ios31/";
const js=["Automix","Mixes","Library"].map(n=>read(root+"Auralis/"+n+".txt","utf8")).concat(read("Windows/app.js","utf8").replace("/*STUDIO*/",()=>read("Windows/studio.js","utf8")));
for (const part of js) new Script(part);
const html=read("Windows/index.html","utf8")
  .replace("/*style*/",()=>read("Windows/style.css","utf8"))
  .replace("<!--app-->",()=>js.map(x=>"<script>"+x+"</script>").join("\n"));
write("Auralis.html",html);
