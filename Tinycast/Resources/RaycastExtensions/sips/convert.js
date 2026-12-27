"use strict";var Jt=Object.create;var de=Object.defineProperty;var Xt=Object.getOwnPropertyDescriptor;var Kt=Object.getOwnPropertyNames;var Zt=Object.getPrototypeOf,qt=Object.prototype.hasOwnProperty;var Je=(t,e)=>(e=Symbol[t])?e:Symbol.for("Symbol."+t),Xe=t=>{throw TypeError(t)};var Qt=(t,e)=>{for(var r in e)de(t,r,{get:e[r],enumerable:!0})},Ke=(t,e,r,n)=>{if(e&&typeof e=="object"||typeof e=="function")for(let s of Kt(e))!qt.call(t,s)&&s!==r&&de(t,s,{get:()=>e[s],enumerable:!(n=Xt(e,s))||n.enumerable});return t};var M=(t,e,r)=>(r=t!=null?Jt(Zt(t)):{},Ke(e||!t||!t.__esModule?de(r,"default",{value:t,enumerable:!0}):r,t)),Yt=t=>Ke(de({},"__esModule",{value:!0}),t);var F=(t,e,r)=>{if(e!=null){typeof e!="object"&&typeof e!="function"&&Xe("Object expected");var n,s;r&&(n=e[Je("asyncDispose")]),n===void 0&&(n=e[Je("dispose")],r&&(s=n)),typeof n!="function"&&Xe("Object not disposable"),s&&(n=function(){try{s.call(this)}catch(i){return Promise.reject(i)}}),t.push([r,n,e])}else r&&t.push([r]);return e},T=(t,e,r)=>{var n=typeof SuppressedError=="function"?SuppressedError:function(a,l,y,h){return h=Error(y),h.name="SuppressedError",h.error=a,h.suppressed=l,h},s=a=>e=r?new n(a,e,"An error was suppressed during disposal"):(r=!0,a),i=a=>{for(;a=t.pop();)try{var l=a[1]&&a[1].call(a[2]);if(a[0])return Promise.resolve(l).then(i,y=>(s(y),i()))}catch(y){s(y)}if(r)throw e};return i()};var mr={};Qt(mr,{default:()=>xt});module.exports=Yt(mr);var S=require("@raycast/api"),$t=require("react");var C=require("@raycast/api"),ne=require("react/jsx-runtime");function we(){return(0,ne.jsxs)(C.ActionPanel.Section,{title:"Settings",children:[(0,ne.jsx)(C.Action,{title:"Configure Command",icon:C.Icon.Gear,shortcut:{modifiers:["cmd","shift"],key:","},onAction:async()=>{await(0,C.openCommandPreferences)()}}),(0,ne.jsx)(C.Action,{title:"Configure Extension",icon:C.Icon.Gear,shortcut:{modifiers:["opt","cmd"],key:","},onAction:async()=>{await(0,C.openExtensionPreferences)()}})]})}var u=require("child_process"),K=require("fs"),oe=M(require("os")),$=M(require("path")),ce=require("@raycast/api");var ee=require("child_process"),I=require("@raycast/api");var ae=require("child_process"),dt=require("crypto"),k=M(require("fs")),L=M(require("os")),x=M(require("path")),c=require("@raycast/api");var H=M(require("react")),P=require("@raycast/api");var Ye=M(require("node:child_process")),et=require("node:buffer"),q=M(require("node:stream")),tt=require("node:util");var rt=require("react/jsx-runtime");var $e=globalThis;var pe=t=>!!t&&typeof t=="object"&&typeof t.removeListener=="function"&&typeof t.emit=="function"&&typeof t.reallyExit=="function"&&typeof t.listeners=="function"&&typeof t.kill=="function"&&typeof t.pid=="number"&&typeof t.on=="function",xe=Symbol.for("signal-exit emitter"),ke=class{constructor(){if(this.emitted={afterExit:!1,exit:!1},this.listeners={afterExit:[],exit:[]},this.count=0,this.id=Math.random(),$e[xe])return $e[xe];Object.defineProperty($e,xe,{value:this,writable:!1,enumerable:!1,configurable:!1})}on(e,r){this.listeners[e].push(r)}removeListener(e,r){let n=this.listeners[e],s=n.indexOf(r);s!==-1&&(s===0&&n.length===1?n.length=0:n.splice(s,1))}emit(e,r,n){if(this.emitted[e])return!1;this.emitted[e]=!0;let s=!1;for(let i of this.listeners[e])s=i(r,n)===!0||s;return e==="exit"&&(s=this.emit("afterExit",r,n)||s),s}},Pe=class{onExit(){return()=>{}}load(){}unload(){}},ve=class{#o;#t;#e;#s;#i;#a;#n;#r;constructor(e){this.#o=process.platform==="win32"?"SIGINT":"SIGHUP",this.#t=new ke,this.#a={},this.#n=!1,this.#r=[],this.#r.push("SIGHUP","SIGINT","SIGTERM"),globalThis.process.platform!=="win32"&&this.#r.push("SIGALRM","SIGABRT","SIGVTALRM","SIGXCPU","SIGXFSZ","SIGUSR2","SIGTRAP","SIGSYS","SIGQUIT","SIGIOT"),globalThis.process.platform==="linux"&&this.#r.push("SIGIO","SIGPOLL","SIGPWR","SIGSTKFLT"),this.#e=e,this.#a={};for(let r of this.#r)this.#a[r]=()=>{let n=this.#e.listeners(r),{count:s}=this.#t,i=e;if(typeof i.__signal_exit_emitter__=="object"&&typeof i.__signal_exit_emitter__.count=="number"&&(s+=i.__signal_exit_emitter__.count),n.length===s){this.unload();let a=this.#t.emit("exit",null,r),l=r==="SIGHUP"?this.#o:r;a||e.kill(e.pid,l)}};this.#i=e.reallyExit,this.#s=e.emit}onExit(e,r){if(!pe(this.#e))return()=>{};this.#n===!1&&this.load();let n=r?.alwaysLast?"afterExit":"exit";return this.#t.on(n,e),()=>{this.#t.removeListener(n,e),this.#t.listeners.exit.length===0&&this.#t.listeners.afterExit.length===0&&this.unload()}}load(){if(!this.#n){this.#n=!0,this.#t.count+=1;for(let e of this.#r)try{let r=this.#a[e];r&&this.#e.on(e,r)}catch{}this.#e.emit=(e,...r)=>this.#l(e,...r),this.#e.reallyExit=e=>this.#c(e)}}unload(){this.#n&&(this.#n=!1,this.#r.forEach(e=>{let r=this.#a[e];if(!r)throw new Error("Listener not defined for signal: "+e);try{this.#e.removeListener(e,r)}catch{}}),this.#e.emit=this.#s,this.#e.reallyExit=this.#i,this.#t.count-=1)}#c(e){return pe(this.#e)?(this.#e.exitCode=e||0,this.#t.emit("exit",this.#e.exitCode,null),this.#i.call(this.#e,this.#e.exitCode)):0}#l(e,...r){let n=this.#s;if(e==="exit"&&pe(this.#e)){typeof r[0]=="number"&&(this.#e.exitCode=r[0]);let s=n.call(this.#e,e,...r);return this.#t.emit("exit",this.#e.exitCode,null),s}else return n.call(this.#e,e,...r)}},Se=null,er=(t,e)=>(Se||(Se=pe(process)?new ve(process):new Pe),Se.onExit(t,e));function tr(t,{timeout:e}={}){let r=new Promise((l,y)=>{t.on("exit",(h,_)=>{l({exitCode:h,signal:_,timedOut:!1})}),t.on("error",h=>{y(h)}),t.stdin&&t.stdin.on("error",h=>{y(h)})}),n=er(()=>{t.kill()});if(e===0||e===void 0)return r.finally(()=>n());let s,i=new Promise((l,y)=>{s=setTimeout(()=>{t.kill("SIGTERM"),y(Object.assign(new Error("Timed out"),{timedOut:!0,signal:"SIGTERM"}))},e)}),a=r.finally(()=>{clearTimeout(s)});return Promise.race([i,a]).finally(()=>n())}var Ie=class extends Error{constructor(){super("The output is too big"),this.name="MaxBufferError"}};function rr(t){let{encoding:e}=t,r=e==="buffer",n=new q.default.PassThrough({objectMode:!1});e&&e!=="buffer"&&n.setEncoding(e);let s=0,i=[];return n.on("data",a=>{i.push(a),s+=a.length}),n.getBufferedValue=()=>r?Buffer.concat(i,s):i.join(""),n.getBufferedLength=()=>s,n}async function Ze(t,e){let r=rr(e);return await new Promise((n,s)=>{let i=a=>{a&&r.getBufferedLength()<=et.constants.MAX_LENGTH&&(a.bufferedData=r.getBufferedValue()),s(a)};(async()=>{try{await(0,tt.promisify)(q.default.pipeline)(t,r),n()}catch(a){i(a)}})(),r.on("data",()=>{r.getBufferedLength()>8e7&&i(new Ie)})}),r.getBufferedValue()}async function qe(t,e){t.destroy();try{return await e}catch(r){return r.bufferedData}}async function nr({stdout:t,stderr:e},{encoding:r},n){let s=Ze(t,{encoding:r}),i=Ze(e,{encoding:r});try{return await Promise.all([n,s,i])}catch(a){return Promise.all([{error:a,exitCode:null,signal:a.signal,timedOut:a.timedOut||!1},qe(t,s),qe(e,i)])}}function ar(t){let e=typeof t=="string"?`
`:10,r=typeof t=="string"?"\r":13;return t[t.length-1]===e&&(t=t.slice(0,-1)),t[t.length-1]===r&&(t=t.slice(0,-1)),t}function Qe(t,e){return t.stripFinalNewline?ar(e):e}function sr({timedOut:t,timeout:e,signal:r,exitCode:n}){return t?`timed out after ${e} milliseconds`:r!=null?`was killed with ${r}`:n!=null?`failed with exit code ${n}`:"failed"}function ir({stdout:t,stderr:e,error:r,signal:n,exitCode:s,command:i,timedOut:a,options:l,parentError:y}){let _=`Command ${sr({timedOut:a,timeout:l?.timeout,signal:n,exitCode:s})}: ${i}`,m=r?`${_}
${r.message}`:_,N=[m,e,t].filter(Boolean).join(`
`);return r?r.originalMessage=r.message:r=y,r.message=N,r.shortMessage=m,r.command=i,r.exitCode=s,r.signal=n,r.stdout=t,r.stderr=e,"bufferedData"in r&&delete r.bufferedData,r}function or({stdout:t,stderr:e,error:r,exitCode:n,signal:s,timedOut:i,command:a,options:l,parentError:y}){if(r||n!==0||s!==null)throw ir({error:r,exitCode:n,signal:s,stdout:t,stderr:e,command:a,timedOut:i,options:l,parentError:y});return t}async function U(t,e,r){if(process.platform!=="darwin")throw new Error("AppleScript is only supported on macOS");let{humanReadableOutput:n,language:s,timeout:i,...a}=Array.isArray(e)?r||{}:e||{},l=n!==!1?[]:["-ss"];s==="JavaScript"&&l.push("-l","JavaScript"),Array.isArray(e)&&l.push("-",...e);let y=Ye.default.spawn("osascript",l,{...a,env:{PATH:"/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"}}),h=tr(y,{timeout:i??1e4});y.stdin.end(t);let[{error:_,exitCode:m,signal:N,timedOut:re},j,V]=await nr(y,{encoding:"utf8"},h),le=Qe({stripFinalNewline:!0},j),ue=Qe({stripFinalNewline:!0},V);return or({stdout:le,stderr:ue,error:_,exitCode:m,signal:N,timedOut:re,command:"osascript",options:r,parentError:new Error})}var nt=async()=>U(`use framework "AppKit"
      use framework "PDFKit"
      
      set pb to current application's NSPasteboard's generalPasteboard()
      set theItems to pb's readObjectsForClasses:({current application's NSURL, current application's NSImage, current application's NSAttributedString}) options:{}
      
      set theImages to {}
      repeat with i from 0 to ((theItems's |count|()) - 1)
        set theItem to (theItems's objectAtIndex:i)
        if (theItem's |class|()) is current application's NSImage then
          copy theItem to end of theImages
        else if (theItem's |class|()) is current application's NSURL then
          if (theItem's absoluteString() as text) ends with ".pdf" then
            set theImage to (current application's PDFDocument's alloc()'s initWithURL:theItem)
          else
            set theImage to (current application's NSImage's alloc()'s initWithContentsOfURL:theItem)
          end if
          if theImage is not missing value then
            copy theImage to end of theImages
          end if
        else if (theItem's |class|()) is current application's NSConcreteAttributedString then
          repeat with i from 0 to ((theItem's |length|()) - 1)
            set attrs to (theItem's attributesAtIndex:i longestEffectiveRange:(missing value) inRange:{i, (theItem's |length|()) - i})
            set theAttachment to (attrs's objectForKey:"NSAttachment")
            if theAttachment is not missing value then
              set cell to theAttachment's attachmentCell()
              set theImage to cell's image()
              copy theImage to end of theImages
            end if
          end repeat
        end if
      end repeat
      
      set tempDir to current application's NSTemporaryDirectory() as text
      set filePaths to {}
      repeat with i from 1 to count theImages
        set theImage to item i of theImages
        set theFile to tempDir & "clipboardImage_" & i
        if theImage's |class|() is current application's PDFDocument then
          set theFile to theFile & ".pdf"
          (theImage's writeToFile:theFile)
        else
          set theFile to theFile & ".png"
          set theTIFFData to theImage's TIFFRepresentation()
          set theBitmap to (current application's NSBitmapImageRep's alloc()'s initWithData:theTIFFData)
          set thePNGData to (theBitmap's representationUsingType:(current application's NSBitmapImageFileTypePNG) |properties|:(current application's NSDictionary's alloc()'s init()))
          (thePNGData's writeToFile:theFile atomically:false)
        end if
        copy theFile to end of filePaths
      end repeat
      
      return filePaths`),at=async t=>{let e=Array.isArray(t)?t:[t];await U(`use framework "Foundation"
      use framework "PDFKit"
      use scripting additions
  
      set thePasteboard to current application's NSPasteboard's generalPasteboard()
      thePasteboard's clearContents()
      
      -- Handle PDFs separately
      set pdfPaths to {"${e.filter(r=>r.endsWith(".pdf")).join('", "')}"}
  
      set pdfItems to current application's NSMutableArray's alloc()'s init()
      repeat with pdfPath in pdfPaths
        if length of pdfPath is not 0 then
          set pdfItem to current application's NSPasteboardItem's alloc()'s init()
          set pdfData to current application's NSData's dataWithContentsOfFile:pdfPath
          pdfItem's setData:pdfData forType:(current application's NSPasteboardTypePDF)
          pdfItems's addObject:pdfItem
        end if
      end repeat
  
      if pdfItems's |count|() > 0 then
        thePasteboard's writeObjects:pdfItems
      end if
        
      -- Handle all other image types
      set theFiles to {"${e.join('", "')}"}
    
      set theImages to {}
      repeat with theFile in theFiles
        if length of theFile is not 0 then
          set theImage to (current application's NSImage's alloc()'s initWithContentsOfFile:theFile)
          if theImage is not missing value then
            copy theImage to end of theImages
          end if
        end if
      end repeat
      
      if (count theImages) > 0 then
        thePasteboard's writeObjects:theImages
      end if`)};var J=M(require("path"));var he=require("child_process");function G(t,e){let r=e?.command,n=e?.language,s=[...e?.leadingArgs?.map(m=>m.toString())||[]],i=e?.trailingArgs||[];!r&&(n===void 0||n==="AppleScript"||n==="JXA")&&(r="/usr/bin/osascript",s.push("-l",n==="JXA"?"JavaScript":"AppleScript",...t.startsWith("/")?[]:["-e"],t,...i.map(m=>m.toString())));let a=process.env;if(e?.command&&(a.PATH=`${a.PATH}:${(0,he.execSync)(`$(/bin/bash -lc 'echo $SHELL') -lc 'echo "$PATH"'`).toString()}`,r=e.command,s.push(t,...i.map(m=>m.toString()))),!r)throw new Error("No command specified.");let l="",y=m=>{console.log(m)},h=(0,he.spawn)(r,s,{env:a});return e?.logDebugMessages&&console.log(`Running shell command "${r} ${s.join(" ")}"`),h.stdout?.on("data",m=>{l+=m.toString(),e?.logIntermediateOutput&&console.log(`Data from script: ${l}`)}),h.stderr?.on("data",m=>{e?.stderrCallback&&e.stderrCallback(m.toString()),e?.logErrors&&console.error(m.toString())}),h.stdin.on("error",m=>{e?.logErrors&&console.error(`Error writing to stdin: ${m}`)}),y=async m=>{m?.length>0&&(h.stdin.cork(),h.stdin.write(`${m}\r
`),process.nextTick(()=>h.stdin.uncork()),e?.logSentMessages&&console.log(`Sent message: ${m}`))},{data:(async()=>new Promise((m,N)=>{let re=e?.timeout?setTimeout(()=>{try{h.kill()}catch(j){e?.logErrors&&console.error(`Error killing process: ${j}`)}return e?.logErrors&&console.error("Script timed out"),h.stdin.end(),h.kill(),N("Script timed out")},e?.timeout):void 0;h.on("close",j=>{if(j!==0)return e?.logErrors&&console.error(`Script exited with code ${j}`),h.stdin.end(),h.kill(),N(`Script exited with code ${j}`);clearTimeout(re);let V;try{V=JSON.parse(l)}catch{V=l.trim()}return e?.logFinalOutput&&console.log(`Script output: ${V}`),m(V)})}))(),sendMessage:y}}var X=require("@raycast/api");function z(t){return t.split(", /").map((e,r)=>r===0?e.trim():`/${e.trim()}`)}async function st(){let t=J.default.join(X.environment.assetsPath,"scripts","finder.scpt"),e=await G(t,{language:"AppleScript",stderrCallback:r=>v("Finder Selection Error",new Error(r))}).data;return Array.isArray(e)?e:z(e)}async function it(){let t=J.default.join(X.environment.assetsPath,"scripts","houdahSpot.scpt"),e=await G(t,{language:"AppleScript",stderrCallback:r=>v("HoudahSpot Selection Error",new Error(r))}).data;return Array.isArray(e)?e:z(e)}async function ot(){let t=J.default.join(X.environment.assetsPath,"scripts","neofinder.scpt"),e=await G(t,{language:"AppleScript",stderrCallback:r=>v("NeoFinder Selection Error",new Error(r))}).data;return Array.isArray(e)?e:z(e)}async function ct(){let t=J.default.join(X.environment.assetsPath,"scripts","pathfinder.scpt"),e=await G(t,{language:"JXA",stderrCallback:r=>v("Path Finder Selection Error",new Error(r))}).data;return Array.isArray(e)?e:z(e)}async function lt(){let t=J.default.join(X.environment.assetsPath,"scripts","qspace.scpt"),e=await G(t,{language:"JXA",stderrCallback:r=>v("QSpace Pro Selection Error",new Error(r))}).data;return Array.isArray(e)?e:z(e)}async function ut(){let t=J.default.join(X.environment.assetsPath,"scripts","forklift-beta.scpt"),e=await G(t,{language:"JXA",stderrCallback:r=>v("ForkLift Selection Error",new Error(r))}).data;return Array.isArray(e)?e:z(e)}var W=async t=>{let e=await c.LocalStorage.getItem("itemsToRemove")??"";await c.LocalStorage.setItem("itemsToRemove",e+`
`+t)},R=async(t,e)=>{let r=x.default.join(L.tmpdir(),`${t}-${(0,dt.randomUUID)()}.${e}`);return{path:r,[Symbol.asyncDispose]:async()=>{k.existsSync(r)&&await k.promises.rm(r,{recursive:!0})}}};var pt=async()=>{let e=(await c.LocalStorage.getItem("itemsToRemove")??"").toString().split(`
`).filter(Boolean);for(let r of e)k.existsSync(r)&&await k.promises.rm(r,{recursive:!0});await c.LocalStorage.removeItem("itemsToRemove")},Ae=async()=>{let t=[],r=(0,c.getPreferenceValues)().inputMethod,n=!1;if(r=="Clipboard")try{let a=z(await nt());if(await c.LocalStorage.setItem("itemsToRemove",a.join(`
`)),a.filter(l=>l.trim().length>0).length>0)return a}catch(a){console.error(`Couldn't get images from clipboard: ${a}`),n=!0}let s=r;try{s=(await(0,c.getFrontmostApplication)()).name}catch(a){console.error(`Couldn't get frontmost application: ${a}`)}try{(r=="Path Finder"||s=="Path Finder")&&(t=await ct())}catch(a){console.error(`Couldn't get images from Path Finder: ${a}`),n=!0}try{(r=="NeoFinder"||s=="NeoFinder")&&(t=await ot())}catch(a){console.error(`Couldn't get images from NeoFinder: ${a}`),n=!0}try{(r=="HoudahSpot"||s=="HoudahSpot")&&(t=await it())}catch(a){console.error(`Couldn't get images from HoudahSpot: ${a}`),n=!0}try{(r=="QSpace"||s=="QSpace Pro"||s=="QSpace")&&(t=await lt())}catch(a){console.error(`Couldn't get images from ${s}: ${a}`),n=!0}try{(r=="ForkLift"||s=="ForkLift")&&(t=await ut())}catch(a){console.error(`Couldn't get images from ForkLift: ${a}`),n=!0}if(t.length>0)return t.filter((a,l)=>t.indexOf(a)===l);let i=await st();return s=="Finder"||r=="Finder"||n?t=i:i.forEach(a=>{a.split("/").at(-2)=="Desktop"&&!t.includes(a)&&t.push(a)}),t.filter((a,l)=>t.indexOf(a)===l)},ht=async t=>{let e="Finder";try{e=(await(0,c.getFrontmostApplication)()).name}catch(n){console.error(`Couldn't get frontmost application: : ${n}`)}let r=(0,c.getPreferenceValues)();r.imageResultHandling=="copyToClipboard"?(await at(t),ft(t)):r.imageResultHandling=="openInPreview"?(await cr(t),ft(t)):r.inputMethod=="NeoFinder"||e=="NeoFinder"?await(0,c.showInFinder)(t[0]):(r.inputMethod=="HoudahSpot"||e=="HoudahSpot")&&await(0,c.showInFinder)(t[0])},me=async()=>(L.cpus()[0].model.includes("Apple")?"arm":"x86")=="arm"?((0,ae.execSync)(`chmod +x "${c.environment.assetsPath}/webp/arm/dwebp"`),(0,ae.execSync)(`chmod +x "${c.environment.assetsPath}/webp/arm/cwebp"`),k.existsSync(`${c.environment.assetsPath}/webp/x86/dwebp`)&&await k.promises.rm(`${c.environment.assetsPath}/webp/x86/dwebp`),k.existsSync(`${c.environment.assetsPath}/webp/x86/cwebp`)&&await k.promises.rm(`${c.environment.assetsPath}/webp/x86/cwebp`),[`${c.environment.assetsPath}/webp/arm/dwebp`,`${c.environment.assetsPath}/webp/arm/cwebp`]):((0,ae.execSync)(`chmod +x "${c.environment.assetsPath}/webp/x86/dwebp"`),(0,ae.execSync)(`chmod +x "${c.environment.assetsPath}/webp/x86/cwebp"`),k.existsSync(`${c.environment.assetsPath}/webp/arm/dwebp`)&&await k.promises.rm(`${c.environment.assetsPath}/webp/arm/dwebp`),k.existsSync(`${c.environment.assetsPath}/webp/arm/cwebp`)&&await k.promises.rm(`${c.environment.assetsPath}/webp/arm/cwebp`),[`${c.environment.assetsPath}/webp/x86/dwebp`,`${c.environment.assetsPath}/webp/x86/cwebp`]);var Ee=async(t,e,r)=>U(`use framework "Foundation"
  use scripting additions

  -- Load SVG image from file
  set svgFilePath to "${e}"
  set svgData to current application's NSData's alloc()'s initWithContentsOfFile:svgFilePath
  
  -- Create image from SVG data
  set svgImage to current application's NSImage's alloc()'s initWithData:svgData
  
  -- Convert image to PNG data
  set tiffData to svgImage's TIFFRepresentation()
  set theBitmap to current application's NSBitmapImageRep's alloc()'s initWithData:tiffData

  try
    set pngData to theBitmap's representationUsingType:(current application's NSBitmapImageFileType${t}) |properties|:(missing value)
  on error
    set pngData to theBitmap's representationUsingType:(current application's NSBitmapImageFileTypePNG) |properties|:(missing value)
  end
  
  -- Save PNG data to file
  pngData's writeToFile:"${r}" atomically:false`),Q=async(t,e,r,n=!1)=>{let s=(0,c.getPreferenceValues)(),i=!n&&s.imageResultHandling=="copyToClipboard",a=!n&&s.imageResultHandling=="openInPreview",l="NSPNGFileType";return t=="JPEG"?l="NSJPEGFileType":t=="TIFF"&&(l="NSTIFFFileType"),U(`use framework "Foundation"
  use framework "PDFKit"
  
  -- Load the PDF file as NSData
  set pdfData to current application's NSData's dataWithContentsOfFile:"${e}"
  
  -- Create a PDFDocument from the PDF data
  set pdfDoc to current application's PDFDocument's alloc()'s initWithData:pdfData

  ${i||a?"set pageImages to current application's NSMutableArray's alloc()'s init()":""}
  
  set pageCount to (pdfDoc's pageCount()) - 1
  repeat with pageIndex from 0 to pageCount
    -- Create an NSImage from each page of the PDF document
    set pdfPage to (pdfDoc's pageAtIndex:pageIndex)
    set pdfRect to (pdfPage's boundsForBox:(current application's kPDFDisplayBoxMediaBox))
    set pdfImage to (current application's NSImage's alloc()'s initWithSize:{item 1 of item 2 of pdfRect, item 2 of item 2 of pdfRect})
    pdfImage's lockFocus()
    (pdfPage's drawWithBox:(current application's kPDFDisplayBoxMediaBox))
    pdfImage's unlockFocus()

    ${i?"pageImages's addObject:pdfImage":`
  
    -- Convert the NSImage to PNG data
    set pngData to pdfImage's TIFFRepresentation()
    set pngRep to (current application's NSBitmapImageRep's imageRepWithData:pngData)
    set pngData to (pngRep's representationUsingType:(current application's ${l}) |properties|:(missing value))
    
    -- Write the PNG data to a new file
    set filePath to "${r}/page-" & pageIndex + 1 & ".${t.toLowerCase()}"
    set fileURL to current application's NSURL's fileURLWithPath:filePath
    ${a?"pageImages's addObject:fileURL":""}
    pngData's writeToURL:fileURL atomically:false`}
  end repeat

  ${a?`
    -- Open the images of each page in Preview, then delete their temporary files
    tell application "Finder"
      set previewPath to POSIX path of ((application file id "com.apple.Preview") as text)
      set previewURL to current application's NSURL's fileURLWithPath:previewPath
    end tell

    set workspace to current application's NSWorkspace's sharedWorkspace()
    set config to current application's NSWorkspaceOpenConfiguration's configuration()
    workspace's openURLs:pageImages withApplicationAtURL:previewURL configuration:config completionHandler:(missing value)
    delay 1
    
    set fileManager to current application's NSFileManager's defaultManager()
    repeat with imageURL in pageImages
      fileManager's removeItemAtURL:imageURL |error|:(missing value)
    end repeat
    `:""}
  
  ${i?`
    -- Copy the image of each page to the clipboard
    set thePasteboard to current application's NSPasteboard's generalPasteboard()
    thePasteboard's clearContents()
    thePasteboard's writeObjects:pageImages`:""}`,{timeout:60*1e3*5})};var cr=async t=>{let e=Array.isArray(t)?t:[t],r=e.some(n=>x.default.extname(n)==".svg");await U(`use framework "Foundation"
    use scripting additions
    set pageImages to {${e.map(n=>`current application's NSURL's fileURLWithPath:"${n}"`).join(", ")}}

    set workspace to current application's NSWorkspace's sharedWorkspace()
    set config to current application's NSWorkspaceOpenConfiguration's configuration()

    ${r?`tell application "Finder"
            set safariPath to POSIX path of ((application file id "com.apple.Safari") as text)
            set safariURL to current application's NSURL's fileURLWithPath:safariPath
          end tell

          workspace's openURLs:pageImages withApplicationAtURL:safariURL configuration:config completionHandler:(missing value)
          
          tell application "Safari"
            set finished to false
            set iter to 0
            repeat while ((count of windows) = 0 or finished is not true) and iter < 10
              delay 0.5
              set iter to iter + 1

              set currentStatus to true
              repeat with doc in (path of documents as list)
                repeat with thePath in {"${e.map(n=>encodeURI(`file://${n}`)).join('", "')}"}
                  if thePath is not in doc then
                    set currentStatus to false
                  end if
                end repeat
              end repeat
              set finished to currentStatus
            end repeat
          end tell
          `:`tell application "Finder"
            set previewPath to POSIX path of ((application file id "com.apple.Preview") as text)
            set previewURL to current application's NSURL's fileURLWithPath:previewPath
          end tell

          workspace's openURLs:pageImages withApplicationAtURL:previewURL configuration:config completionHandler:(missing value)
          
          tell application "Preview"
            set finished to false
            set iter to 0
            repeat while ((count of windows) = 0 or finished is not true) and iter < 10
              delay 0.5
              set iter to iter + 1

              set currentStatus to true
              repeat with doc in (path of documents as list)
                repeat with thePath in {"${e.join('", "')}"}
                  if thePath is not in doc then
                    set currentStatus to false
                  end if
                end repeat
              end repeat
              set finished to currentStatus
            end repeat
          end tell`}`)},ft=t=>{let e=Array.isArray(t)?t:[t];for(let r of e)k.unlinkSync(r)},lr=async()=>U(`use framework "Foundation"
    use scripting additions
    set workspace to current application's NSWorkspace's sharedWorkspace()
    set runningApps to workspace's runningApplications()
    
    set targetApp to missing value
    repeat with theApp in runningApps
      if theApp's ownsMenuBar() then
        set targetApp to theApp
        exit repeat
      end if
    end repeat
    
    if targetApp is missing value then
      return "Finder"
    else
      return targetApp's localizedName() as text
    end if`),ur=async t=>{let e="Finder";try{e=await lr()}catch(r){console.error(`Couldn't get frontmost application: ${r}`)}try{if(e=="Path Finder")return U(`tell application "Path Finder"
        if 1 \u2264 (count finder windows) then
          try
          get POSIX path of (target of finder window 1)
          on error message number -1728
            -- Folder is nonstandard, use container of selection
            tell application "System Events"
              set itemPath to POSIX file "${t}" as alias
              return POSIX path of container of itemPath
            end tell
          end try
        else
          get POSIX path of desktop
        end if
      end tell`)}catch(r){console.error(`Couldn't get current directory of Path Finder: ${r}`)}return U(`tell application "Finder"
    if 1 \u2264 (count Finder windows) then
      try
        return POSIX path of (target of window 1 as alias)
      on error message number -1700
        -- Folder is nonstandard, use container of selection
        set itemPath to POSIX file "${t}" as alias
        return POSIX path of (container of itemPath as alias)
      end try
    else
      return POSIX path of (desktop as alias)
    end if
  end tell`)},mt=async(t,e=!1,r=void 0)=>{let n=(0,c.getPreferenceValues)(),s=await ur(t[0]);return t.map(i=>{let a=i;if(n.imageResultHandling=="saveToDownloads"?a=x.default.join(L.homedir(),"Downloads",x.default.basename(a)):n.imageResultHandling=="saveToDesktop"?a=x.default.join(L.homedir(),"Desktop",x.default.basename(a)):(n.imageResultHandling=="saveInContainingFolder"||n.imageResultHandling=="replaceOriginal")&&(n.inputMethod=="Clipboard"||e)?a=x.default.join(s,x.default.basename(a)):(n.imageResultHandling=="copyToClipboard"||n.imageResultHandling=="openInPreview")&&(a=x.default.join(L.tmpdir(),x.default.basename(a))),a=r?a.replace(x.default.extname(a),`.${r}`):a,n.imageResultHandling!="replaceOriginal"&&L.tmpdir()!=x.default.dirname(a)){let l=2;for(;k.existsSync(a);)a=x.default.join(x.default.dirname(a),x.default.basename(a,x.default.extname(a))+`-${l}${x.default.extname(a)}`),l++}return a})},v=async(t,e,r,n)=>{console.error(e),r?(r.title=t,r.message=n??e.message,r.style=c.Toast.Style.Failure,r.primaryAction={title:"Copy Error",onAction:async()=>{await c.Clipboard.copy(e.message)}}):r=await(0,c.showToast)({title:t,message:n??e.message,style:c.Toast.Style.Failure,primaryAction:{title:"Copy Error",onAction:async()=>{await c.Clipboard.copy(e.message)}}})};var gt=t=>{let e=L.homedir();if(t.startsWith("~"))return t.replace(/^~(?=$|\/|\\)/,e);let r=/^(\/Users\/[^/]+)\/.*/,n=t.match(r);return n?t.replace(n[1],e):t};var bt=require("fs"),Fe=["-s","0","--min","0","--max","0","--minalpha","0","--maxalpha","0","--qcolor","100","--qalpha","100"];async function fr(){let t="";try{t=(0,ee.execSync)(`/bin/zsh -lc 'realpath "$(which brew)"'`).toString().trim()}catch(e){console.error(e)}if(t==="")return await(0,I.showToast)({title:"Homebrew is required to install the AVIF encoder.",message:"Please install Homebrew and try again. Visit https://brew.sh for more information. Once Homebrew is installed, run the command `brew install libavif` to install the AVIF encoder manually (Otherwise, this command will be run automatically).",style:I.Toast.Style.Failure}),!1;if(await(0,I.confirmAlert)({title:"Install AVIF Encoder",message:"The libavif Homebrew formula is required to convert images to/from AVIF format. Would you like to install it now?",primaryAction:{title:"Install"}})){let e=await(0,I.showToast)({title:"Installing AVIF Encoder...",style:I.Toast.Style.Animated});try{if((0,ee.execSync)(`/bin/zsh -ilc '${t} install --quiet libavif || true'`),!dr())throw new Error("The avifenc binary has not been added to the user's $PATH");return e.title="AVIF Encoder installed successfully!",e.style=I.Toast.Style.Success,!0}catch(r){console.error(r),v("Failed to install AVIF Encoder.",r,e,"If you previously attempted to install libavif or avifenc, please run `brew doctor` followed by `brew cleanup` and try again.")}}return await(0,I.showToast)({title:"AVIF Encoder not installed.",style:I.Toast.Style.Failure}),!1}async function dr(){let r=!1,n=0;for(;!r&&n<7;){let s=(0,ee.execSync)("/bin/zsh -lc 'command -v avifenc'").toString().trim();if((0,bt.existsSync)(s)){r=!0;break}await new Promise(i=>setTimeout(i,1e3)),n++}return r}async function Y(){let t=await I.LocalStorage.getItem("avifEncoderPath"),e=await I.LocalStorage.getItem("avifDecoderPath");if(!t||!e)try{t=(0,ee.execSync)(`/bin/zsh -lc 'realpath "$(which avifenc)"'`).toString().trim(),e=(0,ee.execSync)(`/bin/zsh -lc 'realpath "$(which avifdec)"'`).toString().trim(),t&&await I.LocalStorage.setItem("avifEncoderPath",t),e&&await I.LocalStorage.setItem("avifDecoderPath",e)}catch(r){if(await fr())try{return await Y()}catch(n){console.error(n),v("AVIF Encoder not found.",n,void 0,"Please install the libavif Homebrew formula manually and try again.")}else v("AVIF Encoder not found.",r,void 0,"Please install the libavif Homebrew formula and try again.")}if(typeof t!="string"||typeof e!="string")throw new Error("AVIF encoder and decoder paths could not be resolved.");return{encoderPath:t,decoderPath:e}}var Te=require("child_process"),B=require("fs"),A=require("@raycast/api");var Ce=["-d","0"],yt=["/opt/homebrew/bin","/usr/local/bin"];function se(t){for(let e of yt){let r=`${e}/${t}`;if((0,B.existsSync)(r))return(0,B.realpathSync)(r)}try{let e=(0,Te.execFileSync)("/bin/zsh",["-lc",`command -v ${t}`],{encoding:"utf8"}).trim();if(e&&(0,B.existsSync)(e))return(0,B.realpathSync)(e)}catch{}return null}async function pr(){let t=se("brew");if(!t)return await(0,A.showToast)({title:"Homebrew is required to install the JPEG XL encoder.",message:"Please install Homebrew and try again. Visit https://brew.sh for more information. Once Homebrew is installed, run `brew install jpeg-xl` to install the JPEG XL tools manually (Otherwise, this command will be run automatically).",style:A.Toast.Style.Failure}),!1;if(await(0,A.confirmAlert)({title:"Install JPEG XL Encoder",message:"The jpeg-xl Homebrew formula is required to convert images to/from JXL format. Would you like to install it now?",primaryAction:{title:"Install"}})){let e=await(0,A.showToast)({title:"Installing JPEG XL Encoder...",style:A.Toast.Style.Animated});try{if((0,Te.execFileSync)(t,["install","--quiet","jpeg-xl"],{env:{...process.env,PATH:`${yt.join(":")}:${process.env.PATH??""}`}}),!await hr())throw new Error("The cjxl/djxl binaries have not been added to the user's $PATH");return e.title="JPEG XL Encoder installed successfully!",e.style=A.Toast.Style.Success,!0}catch(r){console.error(r),v("Failed to install JPEG XL Encoder.",r,e,"If you previously attempted to install jpeg-xl, please run `brew doctor` followed by `brew cleanup` and try again.")}}return await(0,A.showToast)({title:"JPEG XL Encoder not installed.",style:A.Toast.Style.Failure}),!1}async function hr(){for(let r=0;r<7;r++){if(se("cjxl")&&se("djxl"))return!0;await new Promise(n=>setTimeout(n,1e3))}return!1}async function te(t=!0){let e=await A.LocalStorage.getItem("jxlEncoderPath"),r=await A.LocalStorage.getItem("jxlDecoderPath");if(!e||!r||!(0,B.existsSync)(e)||!(0,B.existsSync)(r)){let n=se("cjxl"),s=se("djxl");if(n&&s)e=n,r=s,await A.LocalStorage.setItem("jxlEncoderPath",e),await A.LocalStorage.setItem("jxlDecoderPath",r);else{if(t&&await pr())return await te(!1);{let i=new Error("JPEG XL encoder and decoder paths could not be resolved.");throw v("JPEG XL Encoder not found.",i,void 0,"Please install the jpeg-xl Homebrew formula manually and try again."),i}}}return{encoderPath:e,decoderPath:r}}function ge(t,e,r){return[...r?["-lossless"]:[],t,"-o",e]}function ie(){return $.default.join(ce.environment.assetsPath,"potrace/potrace")}var wt=["ASTC","AVIF","BMP","DDS","EXR","GIF","HEIC","HEICS","ICNS","ICO","JPEG","JP2","JXL","KTX","PBM","PDF","PNG","PSD","PVR","TGA","TIFF","WEBP","SVG"];async function O(t,e,r,n=!1){let s=(0,ce.getPreferenceValues)();ce.environment.commandName==="tools/convert-images"&&(s.jpegExtension="jpg");let i=[],a=t.map(ye=>gt(ye));for(let[ye,w]of a.entries()){let E=$.default.extname(w).slice(1),Gt=e==="JPEG"?s.jpegExtension:e.toLowerCase(),f=r?.[ye]||(await mt([w],!1,Gt))[0];if(e==="WEBP"&&E.toLowerCase()!=="svg"){let[,d]=await me();if(E.toLowerCase()=="avif"){var l=[];try{let{decoderPath:o}=await Y();let b=F(l,await R("tmp","png"),!0);(0,u.execFileSync)(o,[w,b.path]);(0,u.execFileSync)(d,ge(b.path,f,s.useLosslessConversion))}catch(y){var h=y,_=!0}finally{var m=T(l,h,_);m&&await m}}else if(E.toLowerCase()=="jxl"){var N=[];try{let{decoderPath:o}=await te();let b=F(N,await R("tmp","png"),!0);(0,u.execFileSync)(o,[w,b.path]);(0,u.execFileSync)(d,ge(b.path,f,s.useLosslessConversion))}catch(re){var j=re,V=!0}finally{var le=T(N,j,V);le&&await le}}else if(E.toLowerCase()=="pdf"){let o=$.default.join(f.split("/").slice(0,-1).join("/"),$.default.basename(f,".webp")+" WebP");(0,u.execFileSync)("mkdir",["-p",o]),await Q("PNG",w,o,!0);let b=(0,K.readdirSync)(o).filter(p=>p.endsWith(".png")).sort((p,g)=>p.localeCompare(g,void 0,{numeric:!0})).map(p=>$.default.join(o,p));for(let p of b){let g=p.replace(/\.png$/,".webp");(0,u.execFileSync)(d,ge(p,g,s.useLosslessConversion)),await W(p),i.push(g)}oe.default.tmpdir()===$.default.dirname(f)&&await W(o);continue}else(0,u.execFileSync)(d,ge(w,f,s.useLosslessConversion))}else if(E.toLowerCase()=="svg")if(["AVIF","JXL","PDF","WEBP"].includes(e)){var ue=[];try{let d=F(ue,await R("tmp","png"),!0);await Ee("PNG",w,d.path);await O([d.path],e,[f],!0)}catch(St){var kt=St,Pt=!0}finally{var Re=T(ue,kt,Pt);Re&&await Re}}else await Ee(e,w,f),await O([f],e,[f],!0);else if(e=="SVG"){var _e=[];try{let d=F(_e,await R("tmp","bmp"),!0);(0,u.execFileSync)("chmod",["+x",ie()]);if(E.toLowerCase()=="webp"){var De=[];try{let o=F(De,await R("tmp","png"),!0);let[b]=await me();(0,u.execFileSync)(b,[w,"-o",o.path]);(0,u.execFileSync)("sips",["--setProperty","format","bmp",o.path,"--out",d.path]);(0,u.execFileSync)(ie(),["-s","--tight","-o",f,d.path])}catch(vt){var It=vt,At=!0}finally{var Ue=T(De,It,At);Ue&&await Ue}}else if(E.toLowerCase()=="jxl"){var Le=[];try{let o=F(Le,await R("tmp","png"),!0);let{decoderPath:b}=await te();(0,u.execFileSync)(b,[w,o.path]);(0,u.execFileSync)("sips",["--setProperty","format","bmp",o.path,"--out",d.path]);(0,u.execFileSync)(ie(),["-s","--tight","-o",f,d.path])}catch(Et){var Ft=Et,Tt=!0}finally{var Oe=T(Le,Ft,Tt);Oe&&await Oe}}else if(E.toLowerCase()=="pdf"){let o=$.default.join(f.split("/").slice(0,-1).join("/"),$.default.basename(f,".svg")+" SVG");(0,u.execFileSync)("mkdir",["-p",o]),await Q("PNG",w,o,!0);let b=(0,K.readdirSync)(o).filter(p=>p.endsWith(".png")).sort((p,g)=>p.localeCompare(g,void 0,{numeric:!0})).map(p=>$.default.join(o,p));for(let p of b){let g=p.replace(/\.png$/,".svg");(0,u.execFileSync)("sips",["--setProperty","format","bmp",p,"--out",d.path]),(0,u.execFileSync)(ie(),["-s","--tight","-o",g,d.path]),await W(p),i.push(g)}oe.default.tmpdir()===$.default.dirname(f)&&await W(o);continue}else(0,u.execFileSync)("sips",["--setProperty","format","bmp",w,"--out",d.path]),(0,u.execFileSync)(ie(),["-s","--tight","-o",f,d.path])}catch(Ct){var Rt=Ct,Dt=!0}finally{var Ne=T(_e,Rt,Dt);Ne&&await Ne}}else if(e=="AVIF"){let{encoderPath:d}=await Y();if(E.toLowerCase()=="pdf"){let o=$.default.join(f.split("/").slice(0,-1).join("/"),$.default.basename(f,".avif")+" AVIF");(0,u.execFileSync)("mkdir",["-p",o]),await Q("PNG",w,o,!0);let b=(0,K.readdirSync)(o).filter(p=>p.endsWith(".png")).sort((p,g)=>p.localeCompare(g,void 0,{numeric:!0})).map(p=>$.default.join(o,p));for(let p of b){let g=p.replace(/\.png$/,".avif");(0,u.execFileSync)(d,[...s.useLosslessConversion?Fe:[],p,g]),await W(p),i.push(g)}oe.default.tmpdir()===$.default.dirname(f)&&await W(o);continue}else{var je=[];try{let o=F(je,await R("tmp","png"),!0);await O([w],"PNG",[o.path],!0);(0,u.execFileSync)(d,[...s.useLosslessConversion?Fe:[],o.path,f])}catch(Ut){var Lt=Ut,Ot=!0}finally{var Me=T(je,Lt,Ot);Me&&await Me}}}else if(e=="JXL"){let{encoderPath:d}=await te();if(E.toLowerCase()=="pdf"){let o=$.default.join(f.split("/").slice(0,-1).join("/"),$.default.basename(f,".jxl")+" JXL"),b=o;for(let g=2;(0,K.existsSync)(b);g++)b=`${o} ${g}`;(0,u.execFileSync)("mkdir",["-p",b]),await Q("PNG",w,b,!0);let p=(0,K.readdirSync)(b).filter(g=>g.endsWith(".png")).sort((g,fe)=>g.localeCompare(fe,void 0,{numeric:!0})).map(g=>$.default.join(b,g));for(let g of p){let fe=g.replace(/\.png$/,".jxl");(0,u.execFileSync)(d,[...s.useLosslessConversion?Ce:[],g,fe]),await W(g),i.push(fe)}oe.default.tmpdir()===$.default.dirname(f)&&await W(b);continue}else{var We=[];try{let o=F(We,await R("tmp","png"),!0);await O([w],"PNG",[o.path],!0);(0,u.execFileSync)(d,[...s.useLosslessConversion?Ce:[],o.path,f])}catch(_t){var Nt=_t,jt=!0}finally{var Ve=T(We,Nt,jt);Ve&&await Ve}}}else if(E.toLowerCase()=="webp"){let[d]=await me();(0,u.execFileSync)(d,[w,"-o",f]),(0,u.execFileSync)("sips",["--setProperty","format",e.toLowerCase(),f])}else if(E.toLowerCase()=="pdf"){let d=$.default.basename(w),o=`${d?.substring(0,d.lastIndexOf("."))} ${e}`,b=$.default.join(f.split("/").slice(0,-1).join("/"),o);(0,u.execFileSync)("mkdir",["-p",b]),await Q(e,w,b)}else if(E.toLowerCase()=="avif"){var ze=[];try{let{decoderPath:d}=await Y();let o=F(ze,await R("tmp","png"),!0);(0,u.execFileSync)(d,[w,o.path]);await O([o.path],e,[f],!0)}catch(Mt){var Wt=Mt,Vt=!0}finally{var Be=T(ze,Wt,Vt);Be&&await Be}}else if(E.toLowerCase()=="jxl"){var He=[];try{let{decoderPath:d}=await te();let o=F(He,await R("tmp","png"),!0);(0,u.execFileSync)(d,[w,o.path]);await O([o.path],e,[f],!0)}catch(zt){var Bt=zt,Ht=!0}finally{var Ge=T(He,Bt,Ht);Ge&&await Ge}}else(0,u.execFileSync)("sips",["--setProperty","format",e.toLowerCase(),w,"--out",f]);i.push(f)}return n||await ht(i),i}var Z=require("@raycast/api");async function be(t){if(t.selectedImages.length===0||t.selectedImages.length===1&&t.selectedImages[0]===""){await(0,Z.showToast)({title:"No images selected",message:"No images found in your selection. Make sure the image(s) still exist on the disk. Verify that Raycast has permission to automate Finder and/or third-party file managers under System Settings->Privacy & Security->Automation->Raycast. If using a third-party file manager, make sure the app's index is up to date.",style:Z.Toast.Style.Failure});return}let e=await(0,Z.showToast)({title:t.inProgressMessage,style:Z.Toast.Style.Animated}),r=`image${t.selectedImages.length===1?"":"s"}`;try{let n=await t.operation();return e.title=`${t.successMessage} ${t.selectedImages.length.toString()} ${r}`,e.style=Z.Toast.Style.Success,n}catch(n){await v(`${t.failureMessage} ${t.selectedImages.length.toString()} ${r}`,n,e)}finally{await pt()}}var D=require("react/jsx-runtime");function xt(t){let e=(0,S.getPreferenceValues)(),r=wt.filter(n=>e[`show${n}`]);return(0,$t.useEffect)(()=>{if(t.launchContext&&"convertTo"in t.launchContext){let{convertTo:n}=t.launchContext;n&&Promise.resolve(Ae()).then(async s=>{await be({operation:()=>O(s,n),selectedImages:s,inProgressMessage:"Conversion in progress...",successMessage:"Converted",failureMessage:"Failed to convert"})})}},[t.launchContext]),(0,D.jsxs)(S.List,{searchBarPlaceholder:"Search image transformations...",children:[(0,D.jsx)(S.List.EmptyView,{title:"No Formats Enabled",description:"Enable formats in the command preferences (\u2318\u21E7,)",icon:S.Icon.Image,actions:(0,D.jsx)(S.ActionPanel,{children:(0,D.jsx)(S.Action,{title:"Open Command Preferences",onAction:async()=>await(0,S.openCommandPreferences)(),shortcut:{modifiers:["cmd","shift"],key:","}})})}),r.map(n=>(0,D.jsx)(S.List.Item,{title:n,actions:(0,D.jsxs)(S.ActionPanel,{children:[(0,D.jsx)(S.Action,{title:`Convert to ${n}`,icon:S.Icon.Switch,onAction:async()=>{let s=await Ae();await be({operation:()=>O(s,n),selectedImages:s,inProgressMessage:"Conversion in progress...",successMessage:"Converted",failureMessage:"Failed to convert"})}}),(0,D.jsx)(S.Action.CreateQuicklink,{title:"Create Quicklink",quicklink:{name:`Convert to ${n}`,link:`${process.env.RAYCAST_SCHEME??"raycast"}://extensions/HelloImSteven/sips/convert?context=${encodeURIComponent(JSON.stringify({convertTo:n}))}`}}),(0,D.jsx)(we,{})]})},n))]})}
