"use strict";var Ne=Object.create;var M=Object.defineProperty;var Le=Object.getOwnPropertyDescriptor;var Me=Object.getOwnPropertyNames;var We=Object.getPrototypeOf,je=Object.prototype.hasOwnProperty;var oe=(t,e)=>(e=Symbol[t])?e:Symbol.for("Symbol."+t),ce=t=>{throw TypeError(t)};var Be=(t,e)=>{for(var r in e)M(t,r,{get:e[r],enumerable:!0})},le=(t,e,r,a)=>{if(e&&typeof e=="object"||typeof e=="function")for(let s of Me(e))!je.call(t,s)&&s!==r&&M(t,s,{get:()=>e[s],enumerable:!(a=Le(e,s))||a.enumerable});return t};var S=(t,e,r)=>(r=t!=null?Ne(We(t)):{},le(e||!t||!t.__esModule?M(r,"default",{value:t,enumerable:!0}):r,t)),Ve=t=>le(M({},"__esModule",{value:!0}),t);var W=(t,e,r)=>{if(e!=null){typeof e!="object"&&typeof e!="function"&&ce("Object expected");var a,s;r&&(a=e[oe("asyncDispose")]),a===void 0&&(a=e[oe("dispose")],r&&(s=a)),typeof a!="function"&&ce("Object not disposable"),s&&(a=function(){try{s.call(this)}catch(i){return Promise.reject(i)}}),t.push([r,a,e])}else r&&t.push([r]);return e},H=(t,e,r)=>{var a=typeof SuppressedError=="function"?SuppressedError:function(n,c,d,u){return u=Error(d),u.name="SuppressedError",u.error=n,u.suppressed=c,u},s=n=>e=r?new a(n,e,"An error was suppressed during disposal"):(r=!0,n),i=n=>{for(;n=t.pop();)try{var c=n[1]&&n[1].call(n[2]);if(n[0])return Promise.resolve(c).then(i,d=>(s(d),i()))}catch(d){s(d)}if(r)throw e};return i()};var it={};Be(it,{default:()=>_e});module.exports=Ve(it);var Ue=require("@raycast/api");var re=require("child_process"),L=S(require("fs")),P=S(require("path"));var A=S(require("react")),m=require("@raycast/api");var pe=S(require("node:child_process")),he=require("node:buffer"),O=S(require("node:stream")),me=require("node:util");var ge=require("react/jsx-runtime");var K=globalThis;var j=t=>!!t&&typeof t=="object"&&typeof t.removeListener=="function"&&typeof t.emit=="function"&&typeof t.reallyExit=="function"&&typeof t.listeners=="function"&&typeof t.kill=="function"&&typeof t.pid=="number"&&typeof t.on=="function",J=Symbol.for("signal-exit emitter"),X=class{constructor(){if(this.emitted={afterExit:!1,exit:!1},this.listeners={afterExit:[],exit:[]},this.count=0,this.id=Math.random(),K[J])return K[J];Object.defineProperty(K,J,{value:this,writable:!1,enumerable:!1,configurable:!1})}on(e,r){this.listeners[e].push(r)}removeListener(e,r){let a=this.listeners[e],s=a.indexOf(r);s!==-1&&(s===0&&a.length===1?a.length=0:a.splice(s,1))}emit(e,r,a){if(this.emitted[e])return!1;this.emitted[e]=!0;let s=!1;for(let i of this.listeners[e])s=i(r,a)===!0||s;return e==="exit"&&(s=this.emit("afterExit",r,a)||s),s}},Z=class{onExit(){return()=>{}}load(){}unload(){}},Q=class{#o;#t;#e;#s;#i;#n;#a;#r;constructor(e){this.#o=process.platform==="win32"?"SIGINT":"SIGHUP",this.#t=new X,this.#n={},this.#a=!1,this.#r=[],this.#r.push("SIGHUP","SIGINT","SIGTERM"),globalThis.process.platform!=="win32"&&this.#r.push("SIGALRM","SIGABRT","SIGVTALRM","SIGXCPU","SIGXFSZ","SIGUSR2","SIGTRAP","SIGSYS","SIGQUIT","SIGIOT"),globalThis.process.platform==="linux"&&this.#r.push("SIGIO","SIGPOLL","SIGPWR","SIGSTKFLT"),this.#e=e,this.#n={};for(let r of this.#r)this.#n[r]=()=>{let a=this.#e.listeners(r),{count:s}=this.#t,i=e;if(typeof i.__signal_exit_emitter__=="object"&&typeof i.__signal_exit_emitter__.count=="number"&&(s+=i.__signal_exit_emitter__.count),a.length===s){this.unload();let n=this.#t.emit("exit",null,r),c=r==="SIGHUP"?this.#o:r;n||e.kill(e.pid,c)}};this.#i=e.reallyExit,this.#s=e.emit}onExit(e,r){if(!j(this.#e))return()=>{};this.#a===!1&&this.load();let a=r?.alwaysLast?"afterExit":"exit";return this.#t.on(a,e),()=>{this.#t.removeListener(a,e),this.#t.listeners.exit.length===0&&this.#t.listeners.afterExit.length===0&&this.unload()}}load(){if(!this.#a){this.#a=!0,this.#t.count+=1;for(let e of this.#r)try{let r=this.#n[e];r&&this.#e.on(e,r)}catch{}this.#e.emit=(e,...r)=>this.#l(e,...r),this.#e.reallyExit=e=>this.#c(e)}}unload(){this.#a&&(this.#a=!1,this.#r.forEach(e=>{let r=this.#n[e];if(!r)throw new Error("Listener not defined for signal: "+e);try{this.#e.removeListener(e,r)}catch{}}),this.#e.emit=this.#s,this.#e.reallyExit=this.#i,this.#t.count-=1)}#c(e){return j(this.#e)?(this.#e.exitCode=e||0,this.#t.emit("exit",this.#e.exitCode,null),this.#i.call(this.#e,this.#e.exitCode)):0}#l(e,...r){let a=this.#s;if(e==="exit"&&j(this.#e)){typeof r[0]=="number"&&(this.#e.exitCode=r[0]);let s=a.call(this.#e,e,...r);return this.#t.emit("exit",this.#e.exitCode,null),s}else return a.call(this.#e,e,...r)}},q=null,ze=(t,e)=>(q||(q=j(process)?new Q(process):new Z),q.onExit(t,e));function Ge(t,{timeout:e}={}){let r=new Promise((c,d)=>{t.on("exit",(u,y)=>{c({exitCode:u,signal:y,timedOut:!1})}),t.on("error",u=>{d(u)}),t.stdin&&t.stdin.on("error",u=>{d(u)})}),a=ze(()=>{t.kill()});if(e===0||e===void 0)return r.finally(()=>a());let s,i=new Promise((c,d)=>{s=setTimeout(()=>{t.kill("SIGTERM"),d(Object.assign(new Error("Timed out"),{timedOut:!0,signal:"SIGTERM"}))},e)}),n=r.finally(()=>{clearTimeout(s)});return Promise.race([i,n]).finally(()=>a())}var Y=class extends Error{constructor(){super("The output is too big"),this.name="MaxBufferError"}};function He(t){let{encoding:e}=t,r=e==="buffer",a=new O.default.PassThrough({objectMode:!1});e&&e!=="buffer"&&a.setEncoding(e);let s=0,i=[];return a.on("data",n=>{i.push(n),s+=n.length}),a.getBufferedValue=()=>r?Buffer.concat(i,s):i.join(""),a.getBufferedLength=()=>s,a}async function ue(t,e){let r=He(e);return await new Promise((a,s)=>{let i=n=>{n&&r.getBufferedLength()<=he.constants.MAX_LENGTH&&(n.bufferedData=r.getBufferedValue()),s(n)};(async()=>{try{await(0,me.promisify)(O.default.pipeline)(t,r),a()}catch(n){i(n)}})(),r.on("data",()=>{r.getBufferedLength()>8e7&&i(new Y)})}),r.getBufferedValue()}async function de(t,e){t.destroy();try{return await e}catch(r){return r.bufferedData}}async function Ke({stdout:t,stderr:e},{encoding:r},a){let s=ue(t,{encoding:r}),i=ue(e,{encoding:r});try{return await Promise.all([a,s,i])}catch(n){return Promise.all([{error:n,exitCode:null,signal:n.signal,timedOut:n.timedOut||!1},de(t,s),de(e,i)])}}function Je(t){let e=typeof t=="string"?`
`:10,r=typeof t=="string"?"\r":13;return t[t.length-1]===e&&(t=t.slice(0,-1)),t[t.length-1]===r&&(t=t.slice(0,-1)),t}function fe(t,e){return t.stripFinalNewline?Je(e):e}function qe({timedOut:t,timeout:e,signal:r,exitCode:a}){return t?`timed out after ${e} milliseconds`:r!=null?`was killed with ${r}`:a!=null?`failed with exit code ${a}`:"failed"}function Xe({stdout:t,stderr:e,error:r,signal:a,exitCode:s,command:i,timedOut:n,options:c,parentError:d}){let y=`Command ${qe({timedOut:n,timeout:c?.timeout,signal:a,exitCode:s})}: ${i}`,l=r?`${y}
${r.message}`:y,f=[l,e,t].filter(Boolean).join(`
`);return r?r.originalMessage=r.message:r=d,r.message=f,r.shortMessage=l,r.command=i,r.exitCode=s,r.signal=a,r.stdout=t,r.stderr=e,"bufferedData"in r&&delete r.bufferedData,r}function Ze({stdout:t,stderr:e,error:r,exitCode:a,signal:s,timedOut:i,command:n,options:c,parentError:d}){if(r||a!==0||s!==null)throw Xe({error:r,exitCode:a,signal:s,stdout:t,stderr:e,command:n,timedOut:i,options:c,parentError:d});return t}async function F(t,e,r){if(process.platform!=="darwin")throw new Error("AppleScript is only supported on macOS");let{humanReadableOutput:a,language:s,timeout:i,...n}=Array.isArray(e)?r||{}:e||{},c=a!==!1?[]:["-ss"];s==="JavaScript"&&c.push("-l","JavaScript"),Array.isArray(e)&&c.push("-",...e);let d=pe.default.spawn("osascript",c,{...n,env:{PATH:"/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"}}),u=Ge(d,{timeout:i??1e4});d.stdin.end(t);let[{error:y,exitCode:l,signal:f,timedOut:w},k,x]=await Ke(d,{encoding:"utf8"},u),_=fe({stripFinalNewline:!0},k),R=fe({stripFinalNewline:!0},x);return Ze({stdout:_,stderr:R,error:y,exitCode:l,signal:f,timedOut:w,command:"osascript",options:r,parentError:new Error})}var U=require("child_process"),g=require("@raycast/api");var N=require("child_process"),Pe=require("crypto"),h=S(require("fs")),$=S(require("os")),p=S(require("path")),o=require("@raycast/api");var be=async()=>F(`use framework "AppKit"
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
      
      return filePaths`),ye=async t=>{let e=Array.isArray(t)?t:[t];await F(`use framework "Foundation"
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
      end if`)};var C=S(require("path"));var B=require("child_process");function I(t,e){let r=e?.command,a=e?.language,s=[...e?.leadingArgs?.map(l=>l.toString())||[]],i=e?.trailingArgs||[];!r&&(a===void 0||a==="AppleScript"||a==="JXA")&&(r="/usr/bin/osascript",s.push("-l",a==="JXA"?"JavaScript":"AppleScript",...t.startsWith("/")?[]:["-e"],t,...i.map(l=>l.toString())));let n=process.env;if(e?.command&&(n.PATH=`${n.PATH}:${(0,B.execSync)(`$(/bin/bash -lc 'echo $SHELL') -lc 'echo "$PATH"'`).toString()}`,r=e.command,s.push(t,...i.map(l=>l.toString()))),!r)throw new Error("No command specified.");let c="",d=l=>{console.log(l)},u=(0,B.spawn)(r,s,{env:n});return e?.logDebugMessages&&console.log(`Running shell command "${r} ${s.join(" ")}"`),u.stdout?.on("data",l=>{c+=l.toString(),e?.logIntermediateOutput&&console.log(`Data from script: ${c}`)}),u.stderr?.on("data",l=>{e?.stderrCallback&&e.stderrCallback(l.toString()),e?.logErrors&&console.error(l.toString())}),u.stdin.on("error",l=>{e?.logErrors&&console.error(`Error writing to stdin: ${l}`)}),d=async l=>{l?.length>0&&(u.stdin.cork(),u.stdin.write(`${l}\r
`),process.nextTick(()=>u.stdin.uncork()),e?.logSentMessages&&console.log(`Sent message: ${l}`))},{data:(async()=>new Promise((l,f)=>{let w=e?.timeout?setTimeout(()=>{try{u.kill()}catch(k){e?.logErrors&&console.error(`Error killing process: ${k}`)}return e?.logErrors&&console.error("Script timed out"),u.stdin.end(),u.kill(),f("Script timed out")},e?.timeout):void 0;u.on("close",k=>{if(k!==0)return e?.logErrors&&console.error(`Script exited with code ${k}`),u.stdin.end(),u.kill(),f(`Script exited with code ${k}`);clearTimeout(w);let x;try{x=JSON.parse(c)}catch{x=c.trim()}return e?.logFinalOutput&&console.log(`Script output: ${x}`),l(x)})}))(),sendMessage:d}}var E=require("@raycast/api");function v(t){return t.split(", /").map((e,r)=>r===0?e.trim():`/${e.trim()}`)}async function Fe(){let t=C.default.join(E.environment.assetsPath,"scripts","finder.scpt"),e=await I(t,{language:"AppleScript",stderrCallback:r=>b("Finder Selection Error",new Error(r))}).data;return Array.isArray(e)?e:v(e)}async function $e(){let t=C.default.join(E.environment.assetsPath,"scripts","houdahSpot.scpt"),e=await I(t,{language:"AppleScript",stderrCallback:r=>b("HoudahSpot Selection Error",new Error(r))}).data;return Array.isArray(e)?e:v(e)}async function we(){let t=C.default.join(E.environment.assetsPath,"scripts","neofinder.scpt"),e=await I(t,{language:"AppleScript",stderrCallback:r=>b("NeoFinder Selection Error",new Error(r))}).data;return Array.isArray(e)?e:v(e)}async function ke(){let t=C.default.join(E.environment.assetsPath,"scripts","pathfinder.scpt"),e=await I(t,{language:"JXA",stderrCallback:r=>b("Path Finder Selection Error",new Error(r))}).data;return Array.isArray(e)?e:v(e)}async function Se(){let t=C.default.join(E.environment.assetsPath,"scripts","qspace.scpt"),e=await I(t,{language:"JXA",stderrCallback:r=>b("QSpace Pro Selection Error",new Error(r))}).data;return Array.isArray(e)?e:v(e)}async function xe(){let t=C.default.join(E.environment.assetsPath,"scripts","forklift-beta.scpt"),e=await I(t,{language:"JXA",stderrCallback:r=>b("ForkLift Selection Error",new Error(r))}).data;return Array.isArray(e)?e:v(e)}var ee=async(t,e)=>{let r=p.default.join($.tmpdir(),`${t}-${(0,Pe.randomUUID)()}.${e}`);return{path:r,[Symbol.asyncDispose]:async()=>{h.existsSync(r)&&await h.promises.rm(r,{recursive:!0})}}};var Ae=async()=>{let e=(await o.LocalStorage.getItem("itemsToRemove")??"").toString().split(`
`).filter(Boolean);for(let r of e)h.existsSync(r)&&await h.promises.rm(r,{recursive:!0});await o.LocalStorage.removeItem("itemsToRemove")},Ie=async()=>{let t=[],r=(0,o.getPreferenceValues)().inputMethod,a=!1;if(r=="Clipboard")try{let n=v(await be());if(await o.LocalStorage.setItem("itemsToRemove",n.join(`
`)),n.filter(c=>c.trim().length>0).length>0)return n}catch(n){console.error(`Couldn't get images from clipboard: ${n}`),a=!0}let s=r;try{s=(await(0,o.getFrontmostApplication)()).name}catch(n){console.error(`Couldn't get frontmost application: ${n}`)}try{(r=="Path Finder"||s=="Path Finder")&&(t=await ke())}catch(n){console.error(`Couldn't get images from Path Finder: ${n}`),a=!0}try{(r=="NeoFinder"||s=="NeoFinder")&&(t=await we())}catch(n){console.error(`Couldn't get images from NeoFinder: ${n}`),a=!0}try{(r=="HoudahSpot"||s=="HoudahSpot")&&(t=await $e())}catch(n){console.error(`Couldn't get images from HoudahSpot: ${n}`),a=!0}try{(r=="QSpace"||s=="QSpace Pro"||s=="QSpace")&&(t=await Se())}catch(n){console.error(`Couldn't get images from ${s}: ${n}`),a=!0}try{(r=="ForkLift"||s=="ForkLift")&&(t=await xe())}catch(n){console.error(`Couldn't get images from ForkLift: ${n}`),a=!0}if(t.length>0)return t.filter((n,c)=>t.indexOf(n)===c);let i=await Fe();return s=="Finder"||r=="Finder"||a?t=i:i.forEach(n=>{n.split("/").at(-2)=="Desktop"&&!t.includes(n)&&t.push(n)}),t.filter((n,c)=>t.indexOf(n)===c)},Ce=async t=>{let e="Finder";try{e=(await(0,o.getFrontmostApplication)()).name}catch(a){console.error(`Couldn't get frontmost application: : ${a}`)}let r=(0,o.getPreferenceValues)();r.imageResultHandling=="copyToClipboard"?(await ye(t),ve(t)):r.imageResultHandling=="openInPreview"?(await Qe(t),ve(t)):r.inputMethod=="NeoFinder"||e=="NeoFinder"?await(0,o.showInFinder)(t[0]):(r.inputMethod=="HoudahSpot"||e=="HoudahSpot")&&await(0,o.showInFinder)(t[0])},Ee=async()=>($.cpus()[0].model.includes("Apple")?"arm":"x86")=="arm"?((0,N.execSync)(`chmod +x "${o.environment.assetsPath}/webp/arm/dwebp"`),(0,N.execSync)(`chmod +x "${o.environment.assetsPath}/webp/arm/cwebp"`),h.existsSync(`${o.environment.assetsPath}/webp/x86/dwebp`)&&await h.promises.rm(`${o.environment.assetsPath}/webp/x86/dwebp`),h.existsSync(`${o.environment.assetsPath}/webp/x86/cwebp`)&&await h.promises.rm(`${o.environment.assetsPath}/webp/x86/cwebp`),[`${o.environment.assetsPath}/webp/arm/dwebp`,`${o.environment.assetsPath}/webp/arm/cwebp`]):((0,N.execSync)(`chmod +x "${o.environment.assetsPath}/webp/x86/dwebp"`),(0,N.execSync)(`chmod +x "${o.environment.assetsPath}/webp/x86/cwebp"`),h.existsSync(`${o.environment.assetsPath}/webp/arm/dwebp`)&&await h.promises.rm(`${o.environment.assetsPath}/webp/arm/dwebp`),h.existsSync(`${o.environment.assetsPath}/webp/arm/cwebp`)&&await h.promises.rm(`${o.environment.assetsPath}/webp/arm/cwebp`),[`${o.environment.assetsPath}/webp/x86/dwebp`,`${o.environment.assetsPath}/webp/x86/cwebp`]);var De=async(t,e,r)=>F(`use framework "Foundation"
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
  pngData's writeToFile:"${r}" atomically:false`);var Qe=async t=>{let e=Array.isArray(t)?t:[t],r=e.some(a=>p.default.extname(a)==".svg");await F(`use framework "Foundation"
    use scripting additions
    set pageImages to {${e.map(a=>`current application's NSURL's fileURLWithPath:"${a}"`).join(", ")}}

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
                repeat with thePath in {"${e.map(a=>encodeURI(`file://${a}`)).join('", "')}"}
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
          end tell`}`)},ve=t=>{let e=Array.isArray(t)?t:[t];for(let r of e)h.unlinkSync(r)},Ye=async()=>F(`use framework "Foundation"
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
    end if`),et=async t=>{let e="Finder";try{e=await Ye()}catch(r){console.error(`Couldn't get frontmost application: ${r}`)}try{if(e=="Path Finder")return F(`tell application "Path Finder"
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
      end tell`)}catch(r){console.error(`Couldn't get current directory of Path Finder: ${r}`)}return F(`tell application "Finder"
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
  end tell`)},Re=async(t,e=!1,r=void 0)=>{let a=(0,o.getPreferenceValues)(),s=await et(t[0]);return t.map(i=>{let n=i;if(a.imageResultHandling=="saveToDownloads"?n=p.default.join($.homedir(),"Downloads",p.default.basename(n)):a.imageResultHandling=="saveToDesktop"?n=p.default.join($.homedir(),"Desktop",p.default.basename(n)):(a.imageResultHandling=="saveInContainingFolder"||a.imageResultHandling=="replaceOriginal")&&(a.inputMethod=="Clipboard"||e)?n=p.default.join(s,p.default.basename(n)):(a.imageResultHandling=="copyToClipboard"||a.imageResultHandling=="openInPreview")&&(n=p.default.join($.tmpdir(),p.default.basename(n))),n=r?n.replace(p.default.extname(n),`.${r}`):n,a.imageResultHandling!="replaceOriginal"&&$.tmpdir()!=p.default.dirname(n)){let c=2;for(;h.existsSync(n);)n=p.default.join(p.default.dirname(n),p.default.basename(n,p.default.extname(n))+`-${c}${p.default.extname(n)}`),c++}return n})},b=async(t,e,r,a)=>{console.error(e),r?(r.title=t,r.message=a??e.message,r.style=o.Toast.Style.Failure,r.primaryAction={title:"Copy Error",onAction:async()=>{await o.Clipboard.copy(e.message)}}):r=await(0,o.showToast)({title:t,message:a??e.message,style:o.Toast.Style.Failure,primaryAction:{title:"Copy Error",onAction:async()=>{await o.Clipboard.copy(e.message)}}})},V=t=>{let e=t.replace("#",""),r=e.slice(0,6),a=e.slice(6,8),s=parseInt(r,16),i=s>>16&255,n=s>>8&255,c=s&255;return{red:i,green:n,blue:c,alpha:a?parseInt(a,16):255}};var Te=t=>{let e=$.homedir();if(t.startsWith("~"))return t.replace(/^~(?=$|\/|\\)/,e);let r=/^(\/Users\/[^/]+)\/.*/,a=t.match(r);return a?t.replace(a[1],e):t};var Oe=require("fs");async function tt(){let t="";try{t=(0,U.execSync)(`/bin/zsh -lc 'realpath "$(which brew)"'`).toString().trim()}catch(e){console.error(e)}if(t==="")return await(0,g.showToast)({title:"Homebrew is required to install the AVIF encoder.",message:"Please install Homebrew and try again. Visit https://brew.sh for more information. Once Homebrew is installed, run the command `brew install libavif` to install the AVIF encoder manually (Otherwise, this command will be run automatically).",style:g.Toast.Style.Failure}),!1;if(await(0,g.confirmAlert)({title:"Install AVIF Encoder",message:"The libavif Homebrew formula is required to convert images to/from AVIF format. Would you like to install it now?",primaryAction:{title:"Install"}})){let e=await(0,g.showToast)({title:"Installing AVIF Encoder...",style:g.Toast.Style.Animated});try{if((0,U.execSync)(`/bin/zsh -ilc '${t} install --quiet libavif || true'`),!rt())throw new Error("The avifenc binary has not been added to the user's $PATH");return e.title="AVIF Encoder installed successfully!",e.style=g.Toast.Style.Success,!0}catch(r){console.error(r),b("Failed to install AVIF Encoder.",r,e,"If you previously attempted to install libavif or avifenc, please run `brew doctor` followed by `brew cleanup` and try again.")}}return await(0,g.showToast)({title:"AVIF Encoder not installed.",style:g.Toast.Style.Failure}),!1}async function rt(){let r=!1,a=0;for(;!r&&a<7;){let s=(0,U.execSync)("/bin/zsh -lc 'command -v avifenc'").toString().trim();if((0,Oe.existsSync)(s)){r=!0;break}await new Promise(i=>setTimeout(i,1e3)),a++}return r}async function z(){let t=await g.LocalStorage.getItem("avifEncoderPath"),e=await g.LocalStorage.getItem("avifDecoderPath");if(!t||!e)try{t=(0,U.execSync)(`/bin/zsh -lc 'realpath "$(which avifenc)"'`).toString().trim(),e=(0,U.execSync)(`/bin/zsh -lc 'realpath "$(which avifdec)"'`).toString().trim(),t&&await g.LocalStorage.setItem("avifEncoderPath",t),e&&await g.LocalStorage.setItem("avifDecoderPath",e)}catch(r){if(await tt())try{return await z()}catch(a){console.error(a),b("AVIF Encoder not found.",a,void 0,"Please install the libavif Homebrew formula manually and try again.")}else b("AVIF Encoder not found.",r,void 0,"Please install the libavif Homebrew formula and try again.")}if(typeof t!="string"||typeof e!="string")throw new Error("AVIF encoder and decoder paths could not be resolved.");return{encoderPath:t,decoderPath:e}}var te={aliceblue:"#F0F8FFFF",antiquewhite:"#FAEBD7FF",aqua:"#00FFFFFF",aquamarine:"#7FFFD4FF",azure:"#F0FFFFFF",beige:"#F5F5DCFF",bisque:"#FFE4C4FF",black:"#000000FF",blanchedalmond:"#FFEBCDFF",blue:"#0000FFFF",blueviolet:"#8A2BE2FF",brown:"#A52A2AFF",burlywood:"#DEB887FF",cadetblue:"#5F9EA0FF",chartreuse:"#7FFF00FF",chocolate:"#D2691EFF",coral:"#FF7F50FF",cornflowerblue:"#6495EDFF",cornsilk:"#FFF8DCFF",crimson:"#DC143CFF",cyan:"#00FFFFFF",darkblue:"#00008BFF",darkcyan:"#008B8BFF",darkgoldenrod:"#B8860BFF",darkgray:"#A9A9A9FF",darkgrey:"#A9A9A9FF",darkgreen:"#006400FF",darkkhaki:"#BDB76BFF",darkmagenta:"#8B008BFF",darkolivegreen:"#556B2FFF",darkorange:"#FF8C00FF",darkorchid:"#9932CCFF",darkred:"#8B0000FF",darksalmon:"#E9967AFF",darkseagreen:"#8FBC8FFF",darkslateblue:"#483D8BFF",darkslategray:"#2F4F4FFF",darkslategrey:"#2F4F4FFF",darkturquoise:"#00CED1FF",darkviolet:"#9400D3FF",deeppink:"#FF1493FF",deepskyblue:"#00BFFFFF",dimgray:"#696969FF",dimgrey:"#696969FF",dodgerblue:"#1E90FFFF",firebrick:"#B22222FF",floralwhite:"#FFFAF0FF",forestgreen:"#228B22FF",fuchsia:"#FF00FFFF",gainsboro:"#DCDCDCFF",ghostwhite:"#F8F8FFFF",gold:"#FFD700FF",goldenrod:"#DAA520FF",gray:"#808080FF",grey:"#808080FF",green:"#008000FF",greenyellow:"#ADFF2FFF",honeydew:"#F0FFF0FF",hotpink:"#FF69B4FF",indianred:"#CD5C5CFF",indigo:"#4B0082FF",ivory:"#FFFFF0FF",khaki:"#F0E68CFF",lavender:"#E6E6FAFF",lavenderblush:"#FFF0F5FF",lawngreen:"#7CFC00FF",lemonchiffon:"#FFFACDFF",lightblue:"#ADD8E6FF",lightcoral:"#F08080FF",lightcyan:"#E0FFFFFF",lightgoldenrodyellow:"#FAFAD2FF",lightgray:"#D3D3D3FF",lightgrey:"#D3D3D3FF",lightgreen:"#90EE90FF",lightpink:"#FFB6C1FF",lightsalmon:"#FFA07AFF",lightseagreen:"#20B2AAFF",lightskyblue:"#87CEFAFF",lightslategray:"#778899FF",lightslategrey:"#778899FF",lightsteelblue:"#B0C4DEFF",lightyellow:"#FFFFE0FF",lime:"#00FF00FF",limegreen:"#32CD32FF",linen:"#FAF0E6FF",magenta:"#FF00FFFF",maroon:"#800000FF",mediumaquamarine:"#66CDAAFF",mediumblue:"#0000CDFF",mediumorchid:"#BA55D3FF",mediumpurple:"#9370D8FF",mediumseagreen:"#3CB371FF",mediumslateblue:"#7B68EEFF",mediumspringgreen:"#00FA9AFF",mediumturquoise:"#48D1CCFF",mediumvioletred:"#C71585FF",midnightblue:"#191970FF",mintcream:"#F5FFFAFF",mistyrose:"#FFE4E1FF",moccasin:"#FFE4B5FF",navajowhite:"#FFDEADFF",navy:"#000080FF",oldlace:"#FDF5E6FF",olive:"#808000FF",olivedrab:"#6B8E23FF",orange:"#FFA500FF",orangered:"#FF4500FF",orchid:"#DA70D6FF",palegoldenrod:"#EEE8AAFF",palegreen:"#98FB98FF",paleturquoise:"#AFEEEEFF",palevioletred:"#D87093FF",papayawhip:"#FFEFD5FF",peachpuff:"#FFDAB9FF",peru:"#CD853FFF",pink:"#FFC0CBFF",plum:"#DDA0DDFF",powderblue:"#B0E0E6FF",purple:"#800080FF",rebeccapurple:"#663399FF",red:"#FF0000FF",rosybrown:"#BC8F8FFF",royalblue:"#4169E1FF",saddlebrown:"#8B4513FF",salmon:"#FA8072FF",sandybrown:"#F4A460FF",seagreen:"#2E8B57FF",seashell:"#FFF5EEFF",sienna:"#A0522DFF",silver:"#C0C0C0FF",skyblue:"#87CEEBFF",slateblue:"#6A5ACDFF",slategray:"#708090FF",slategrey:"#708090FF",snow:"#FFFAFAFF",springgreen:"#00FF7FFF",steelblue:"#4682B4FF",tan:"#D2B48CFF",teal:"#008080FF",thistle:"#D8BFD8FF",tomato:"#FF6347FF",turquoise:"#40E0D0FF",violet:"#EE82EEFF",wheat:"#F5DEB3FF",white:"#FFFFFFFF",whitesmoke:"#F5F5F5FF",yellow:"#FFFF00FF",yellowgreen:"#9ACD32FF"};var at=`
ObjC.import("CoreGraphics");
ObjC.import("CoreImage");
ObjC.import("ImageIO");
ObjC.import("Foundation");

function run(argv) {
  const sourcePath = argv[0];
  const outputPath = argv[1];
  const r = parseFloat(argv[2]) / 255.0;
  const g = parseFloat(argv[3]) / 255.0;
  const b = parseFloat(argv[4]) / 255.0;

  const sourceURL = $.NSURL.fileURLWithPath(sourcePath);
  const imageSource = $.CGImageSourceCreateWithURL(sourceURL, null);
  if (!imageSource) {
    throw new Error("Failed to open image: " + sourcePath);
  }

  let srcImg = $.CGImageSourceCreateImageAtIndex(imageSource, 0, null);
  if (!srcImg) {
    throw new Error("Failed to decode image: " + sourcePath);
  }

  const cfProps = $.CGImageSourceCopyPropertiesAtIndex(imageSource, 0, null);
  const propsObj = cfProps ? ObjC.deepUnwrap(ObjC.castRefToObject(cfProps)) : {};

  const orientation = typeof propsObj.Orientation === "number" ? propsObj.Orientation : 1;
  if (orientation > 1 && orientation <= 8) {
    const ciImage = $.CIImage.imageWithCGImage(srcImg).imageByApplyingOrientation(orientation);
    const ciContext = $.CIContext.alloc.init;
    const orientedImg = ciContext.createCGImageFromRect(ciImage, ciImage.extent);
    if (orientedImg) {
      srcImg = orientedImg;
    }
  }

  const width = $.CGImageGetWidth(srcImg);
  const height = $.CGImageGetHeight(srcImg);
  if (!width || !height) {
    throw new Error("Image has invalid dimensions: " + sourcePath);
  }

  const srcCS = $.CGImageGetColorSpace(srcImg);
  const model = srcCS ? Number($.CGColorSpaceGetModel(srcCS)) : -1;
  const targetCS =
    srcCS && model === Number($.kCGColorSpaceModelRGB)
      ? srcCS
      : $.CGColorSpaceCreateWithName($.kCGColorSpaceSRGB);

  const ctx = $.CGBitmapContextCreate(
    null,
    width,
    height,
    8,
    width * 4,
    targetCS,
    $.kCGImageAlphaNoneSkipLast,
  );
  if (!ctx) {
    throw new Error("Failed to create RGB bitmap context for: " + sourcePath);
  }

  const bgColor = $.CGColorCreateSRGB(r, g, b, 1.0);
  $.CGContextSetFillColorWithColor(ctx, bgColor);
  $.CGContextFillRect(ctx, $.CGRectMake(0, 0, width, height));
  $.CGContextDrawImage(ctx, $.CGRectMake(0, 0, width, height), srcImg);

  const outImg = $.CGBitmapContextCreateImage(ctx);
  if (!outImg) {
    throw new Error("Failed to create output image for: " + sourcePath);
  }

  const outProps = {};
  if (typeof propsObj.DPIWidth === "number") outProps.DPIWidth = propsObj.DPIWidth;
  if (typeof propsObj.DPIHeight === "number") outProps.DPIHeight = propsObj.DPIHeight;

  const outURL = $.NSURL.fileURLWithPath(outputPath);
  const dest = $.CGImageDestinationCreateWithURL(outURL, $("public.png"), 1, null);
  if (!dest) {
    throw new Error("Failed to create PNG destination: " + outputPath);
  }

  $.CGImageDestinationAddImage(dest, outImg, Object.keys(outProps).length ? $(outProps) : null);
  if (!$.CGImageDestinationFinalize(dest)) {
    throw new Error("Failed to write PNG without alpha channel: " + outputPath);
  }

  return outputPath;
}
`;function ae(t){let e=t?.trim();if(!e)return{red:255,green:255,blue:255,alpha:255};let r=e.match(/^#?([0-9A-Fa-f]{3})$/);if(r){let[s,i,n]=r[1].split("");return V(`#${s}${s}${i}${i}${n}${n}`)}if(e.match(/^#?[0-9A-Fa-f]{6}$/))return V(e);let a=e.toLowerCase().replaceAll(" ","");if(Object.prototype.hasOwnProperty.call(te,a))return V(te[a]);throw new Error(`'${t}' is not a valid color string. Please provide a valid hex color (e.g. #FFFFFF or #FFF) or named HTML color (e.g. white).`)}function nt(t,e,r,a,s=L.existsSync){let i=new Set(a),n=f=>r.includes(f)||i.has(f)?!0:f===e?!1:s(f);if(!n(t))return t;let c=P.default.dirname(t),d=P.default.extname(t),u=P.default.basename(t,d),y=2,l=P.default.join(c,`${u}-${y}${d}`);for(;n(l);)y++,l=P.default.join(c,`${u}-${y}${d}`);return l}async function st(t,e,r){await F(at,[t,e,String(r.red),String(r.green),String(r.blue)],{language:"JavaScript",timeout:60*1e3*5})}async function ne(t,e){let r=ae(e),a=t.map(l=>Te(l)),s=[],i=Date.now();for(let[l,f]of a.entries()){var n=[];try{let w=P.default.extname(f).toLowerCase();if(w===".pdf")throw new Error("PDF files are not supported by Remove Alpha Channel.");let k=w===".png";let x=(await Re([f],!1,k?void 0:"png"))[0];let _=nt(x,f,s,a.slice(l+1));let R=f;let T=W(n,await ee(`sips-remove-alpha-src-${i}-${l}`,"png"),!0);let ie=W(n,await ee(`sips-remove-alpha-out-${i}-${l}`,"png"),!0);if(w===".webp"){let[G]=await Ee();(0,re.execFileSync)(G,[f,"-o",T.path]),R=T.path}else if(w===".avif"){let{decoderPath:G}=await z();(0,re.execFileSync)(G,[f,T.path]),R=T.path}else w===".svg"&&(await De("PNG",f,T.path),R=T.path);await st(R,ie.path,r);await L.promises.mkdir(P.default.dirname(_),{recursive:!0});await L.promises.copyFile(ie.path,_);s.push(_)}catch(c){var d=c,u=!0}finally{var y=H(n,d,u);y&&await y}}return await Ce(s),s}var D=require("@raycast/api");async function se(t){if(t.selectedImages.length===0||t.selectedImages.length===1&&t.selectedImages[0]===""){await(0,D.showToast)({title:"No images selected",message:"No images found in your selection. Make sure the image(s) still exist on the disk. Verify that Raycast has permission to automate Finder and/or third-party file managers under System Settings->Privacy & Security->Automation->Raycast. If using a third-party file manager, make sure the app's index is up to date.",style:D.Toast.Style.Failure});return}let e=await(0,D.showToast)({title:t.inProgressMessage,style:D.Toast.Style.Animated}),r=`image${t.selectedImages.length===1?"":"s"}`;try{let a=await t.operation();return e.title=`${t.successMessage} ${t.selectedImages.length.toString()} ${r}`,e.style=D.Toast.Style.Success,a}catch(a){await b(`${t.failureMessage} ${t.selectedImages.length.toString()} ${r}`,a,e)}finally{await Ae()}}async function _e(t){let{bgcolor:e}=t.arguments,r=(0,Ue.getPreferenceValues)(),a=e?.trim()||r.defaultBgColor?.trim()||"#FFFFFF";try{ae(a)}catch(i){await b("Invalid color string provided.",i);return}let s=await Ie();await se({operation:()=>ne(s,a),selectedImages:s,inProgressMessage:"Removing alpha channel...",successMessage:"Removed alpha channel from",failureMessage:"Failed to remove alpha channel from"})}
