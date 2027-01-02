/* Lucas Defachelle — interactions du site public, sans dépendance externe */
(function(){
  "use strict";
  var root=document.documentElement;
  root.classList.add("js");
  var reduce=window.matchMedia&&window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  /* En-tête */
  var header=document.getElementById("siteHeader");
  var scrollProgress=document.getElementById("scrollProgress");
  function onHeaderScroll(){
    if(header)header.classList.toggle("is-scrolled",window.scrollY>24);
    if(scrollProgress){
      var doc=document.documentElement;
      var max=doc.scrollHeight-window.innerHeight;
      var ratio=max>0?Math.min(1,Math.max(0,window.scrollY/max)):0;
      scrollProgress.style.transform="scaleX("+ratio+")";
    }
  }
  window.addEventListener("scroll",onHeaderScroll,{passive:true});
  onHeaderScroll();

  /* Menu mobile */
  var menuToggle=document.getElementById("menuToggle");
  var mobileMenu=document.getElementById("mobileMenu");
  function setMenu(open){
    if(!menuToggle||!mobileMenu)return;
    mobileMenu.classList.toggle("is-open",open);
    menuToggle.setAttribute("aria-expanded",open?"true":"false");
    menuToggle.setAttribute("aria-label",open?"Fermer le menu":"Ouvrir le menu");
  }
  if(menuToggle&&mobileMenu){
    menuToggle.addEventListener("click",function(){setMenu(!mobileMenu.classList.contains("is-open"));});
    mobileMenu.querySelectorAll("a").forEach(function(link){link.addEventListener("click",function(){setMenu(false);});});
    document.addEventListener("keydown",function(e){if(e.key==="Escape")setMenu(false);});
    window.addEventListener("resize",function(){if(window.innerWidth>960)setMenu(false);});
  }

  /* Lumière suivant le pointeur sur ordinateur */
  var finePointer=window.matchMedia&&window.matchMedia("(pointer:fine)").matches;
  var heroHome=document.getElementById("accueil");
  var heroSpot=document.getElementById("heroSpot");
  if(finePointer&&heroHome&&heroSpot){
    var heroRaf=null;
    heroHome.addEventListener("pointermove",function(e){
      var px=e.clientX,py=e.clientY;
      if(heroRaf)return;
      heroRaf=requestAnimationFrame(function(){
        var r=heroHome.getBoundingClientRect();
        var x=Math.max(0,Math.min(100,(px-r.left)/r.width*100));
        var y=Math.max(0,Math.min(100,(py-r.top)/r.height*100));
        heroSpot.style.setProperty("--mx",x+"%");
        heroSpot.style.setProperty("--my",y+"%");
        heroRaf=null;
      });
    });
  }
  if(finePointer){
    Array.prototype.forEach.call(document.querySelectorAll(".plan, .trust-card"),function(card){
      card.addEventListener("pointermove",function(e){
        var r=card.getBoundingClientRect();
        card.style.setProperty("--mx",(e.clientX-r.left)+"px");
        card.style.setProperty("--my",(e.clientY-r.top)+"px");
      });
    });
  }

  /* Apparitions douces au défilement */
  var revealItems=Array.prototype.slice.call(document.querySelectorAll(".reveal"));
  if(reduce||!("IntersectionObserver" in window)){
    revealItems.forEach(function(el){el.classList.add("is-in");});
  }else{
    var revealObserver=new IntersectionObserver(function(entries,observer){
      entries.forEach(function(entry){
        if(entry.isIntersecting){entry.target.classList.add("is-in");observer.unobserve(entry.target);}
      });
    },{rootMargin:"0px 0px -7% 0px",threshold:.08});
    revealItems.forEach(function(el){revealObserver.observe(el);});
  }

  /* Lien actif dans la navigation */
  var navLinks=Array.prototype.slice.call(document.querySelectorAll(".nav-link"));
  var tracked=["prestations","comparaison","process","confiance","faq"];
  function setActive(id){
    navLinks.forEach(function(link){
      var on=link.getAttribute("href")==="#"+id;
      link.classList.toggle("is-active",on);
      if(on)link.setAttribute("aria-current","location");else link.removeAttribute("aria-current");
    });
  }
  if("IntersectionObserver" in window){
    var spy=new IntersectionObserver(function(entries){
      entries.forEach(function(entry){if(entry.isIntersecting)setActive(entry.target.id);});
    },{rootMargin:"-38% 0px -52% 0px",threshold:0});
    tracked.forEach(function(id){var el=document.getElementById(id);if(el)spy.observe(el);});
  }

  /* Lecteur de démonstration dans le héros */
  var screen=document.getElementById("demoScreen");
  if(screen){
    var slider=document.getElementById("demoSlider");
    var playhead=document.getElementById("demoPlayhead");
    var toggle=document.getElementById("demoToggle");
    var timeEl=document.getElementById("demoTime");
    var capA=document.getElementById("capA");
    var capB=document.getElementById("capB");
    var sceneLabel=document.getElementById("demoScene");
    var clips=Array.prototype.slice.call(document.querySelectorAll(".clip"));
    var dots=Array.prototype.slice.call(document.querySelectorAll(".phone-steps i"));
    var scenes=[
      {at:0,a:"Le montage",b:"change tout."},
      {at:27,a:"Chaque coupe",b:"a une intention."},
      {at:51,a:"Le rythme",b:"se ressent."},
      {at:72,a:"Le détail",b:"reste."},
      {at:90,a:"Prêt à",b:"publier."}
    ];
    var duration=42;
    var progress=0;
    var currentScene=-1;
    var playing=false;
    var rafId=null;
    var lastTs=0;
    var userTouched=false;
    var autoStarted=false;
    var speedButton=document.getElementById("demoSpeed");
    var speedIndex=0;
    var speeds=[1,1.55,.65];
    var speedLabels=["1×","1,5×","0,65×"];
    if(speedButton){
      speedButton.addEventListener("click",function(){
        speedIndex=(speedIndex+1)%speeds.length;
        speedButton.textContent=speedLabels[speedIndex];
        speedButton.setAttribute("aria-label","Vitesse de lecture : "+speedLabels[speedIndex].replace("×"," fois"));
        showToast("Vitesse de lecture : "+speedLabels[speedIndex]);
      });
    }
    var moodButtons=Array.prototype.slice.call(document.querySelectorAll(".mode-btn"));
    moodButtons.forEach(function(btn){
      btn.addEventListener("click",function(){
        var mood=btn.getAttribute("data-mood")||"impact";
        screen.setAttribute("data-mood",mood);
        moodButtons.forEach(function(other){other.setAttribute("aria-pressed",other===btn?"true":"false");});
      });
    });
    function two(n){return n<10?"0"+n:String(n);}
    function clock(sec){var s=Math.max(0,Math.round(sec));return two(Math.floor(s/60))+":"+two(s%60);}
    function updateDemo(p,animate){
      progress=Math.max(0,Math.min(100,p));
      var seconds=duration*progress/100;
      if(slider){slider.value=String(progress);slider.style.setProperty("--p",progress+"%");slider.setAttribute("aria-valuetext",clock(seconds)+" sur "+clock(duration));}
      if(playhead)playhead.style.left=progress+"%";
      if(timeEl)timeEl.textContent=clock(seconds)+" / "+clock(duration);
      var idx=0;
      for(var i=0;i<scenes.length;i++){if(progress>=scenes[i].at)idx=i;}
      clips.forEach(function(clip,i){clip.classList.toggle("is-active",i===idx);});
      dots.forEach(function(dot,i){dot.classList.toggle("is-on",i<=idx);});
      if(idx!==currentScene){
        currentScene=idx;
        if(capA)capA.textContent=scenes[idx].a;
        if(capB)capB.textContent=scenes[idx].b;
        if(sceneLabel)sceneLabel.textContent="Scène "+two(idx+1)+" / "+two(scenes.length);
        if(animate){
          screen.classList.remove("is-cut");
          void screen.offsetWidth;
          screen.classList.add("is-cut");
        }
      }
    }
    function stopDemo(){
      playing=false;
      if(rafId!==null){cancelAnimationFrame(rafId);rafId=null;}
      if(toggle){toggle.setAttribute("aria-pressed","false");toggle.setAttribute("aria-label","Lire la démonstration");}
    }
    function tick(ts){
      if(!playing)return;
      if(!lastTs)lastTs=ts;
      var delta=Math.min(80,ts-lastTs);
      lastTs=ts;
      var next=progress+(delta/1000)*(100/28)*speeds[speedIndex];
      if(next>=100){updateDemo(100,true);stopDemo();if(toggle)toggle.setAttribute("aria-label","Relire la démonstration");return;}
      updateDemo(next,true);
      rafId=requestAnimationFrame(tick);
    }
    function playDemo(){
      if(playing)return;
      if(progress>=99.9)updateDemo(0,true);
      playing=true;lastTs=0;
      if(toggle){toggle.setAttribute("aria-pressed","true");toggle.setAttribute("aria-label","Mettre la démonstration en pause");}
      rafId=requestAnimationFrame(tick);
    }
    updateDemo(0,false);
    if(slider){
      slider.addEventListener("input",function(){userTouched=true;stopDemo();updateDemo(parseFloat(slider.value),true);});
    }
    clips.forEach(function(clip){
      clip.addEventListener("click",function(){
        userTouched=true;stopDemo();
        var start=parseFloat(clip.getAttribute("data-start")||"0");
        updateDemo(start,true);
      });
    });
    if(toggle){
      toggle.addEventListener("click",function(){
        userTouched=true;
        if(playing)stopDemo();else playDemo();
      });
    }
    if(!reduce){
      var heroVisual=document.querySelector(".hero-visual");
      if("IntersectionObserver" in window&&heroVisual){
        var demoObserver=new IntersectionObserver(function(entries){
          entries.forEach(function(entry){
            if(entry.isIntersecting&&!autoStarted&&!userTouched){
              autoStarted=true;
              window.setTimeout(function(){if(!userTouched&&!playing&&progress<1)playDemo();},520);
            }
          });
        },{threshold:.32});
        demoObserver.observe(heroVisual);
      }else{
        window.setTimeout(function(){if(!userTouched)playDemo();},600);
      }
    }
  }

  /* Comparateur avant / après */
  var compare=document.getElementById("compare");
  var compareSlider=document.getElementById("compareSlider");
  if(compare&&compareSlider){
    var updateCompare=function(){
      var value=parseFloat(compareSlider.value);
      compare.style.setProperty("--reveal",value+"%");
      compareSlider.setAttribute("aria-valuetext",Math.round(value)+" % de l’image brute visible à gauche");
    };
    compareSlider.addEventListener("input",updateCompare);
    updateCompare();
  }

  /* Toast accessible */
  var toast=document.getElementById("toast");
  var toastTimer=null;
  function showToast(message){
    if(!toast)return;
    toast.textContent=message;
    toast.classList.add("is-visible");
    if(toastTimer)window.clearTimeout(toastTimer);
    toastTimer=window.setTimeout(function(){toast.classList.remove("is-visible");},3400);
  }

  /* Copie dans le presse-papiers, avec repli pour anciens navigateurs */
  function copyText(text){
    if(navigator.clipboard&&window.isSecureContext){return navigator.clipboard.writeText(text);}
    return new Promise(function(resolve,reject){
      var area=document.createElement("textarea");
      area.value=text;area.setAttribute("readonly","");
      area.style.position="fixed";area.style.left="-9999px";area.style.top="0";
      document.body.appendChild(area);area.focus();area.select();
      try{var ok=document.execCommand("copy");document.body.removeChild(area);if(ok)resolve();else reject(new Error("copy"));}
      catch(err){document.body.removeChild(area);reject(err);}
    });
  }

  var emailCopy=document.getElementById("copyEmail");
  if(emailCopy){
    emailCopy.addEventListener("click",function(){
      copyText("lucasdefachelledewilde@gmail.com").then(function(){showToast("Adresse e-mail copiée.");}).catch(function(){showToast("Copie impossible ici : sélectionnez l’adresse manuellement.");});
    });
  }

  /* Configurateur de brief */
  var form=document.getElementById("briefForm");
  if(form){
    var plans={
      short:{name:"Short vertical",price:10,detail:"1 vidéo en 9:16, montage, sous-titres et habillage. 2 séries de retouches. Livraison sous 72 h."},
      pack:{name:"Pack de 3 Shorts",price:25,detail:"3 vidéos en 9:16, montage et sous-titres. 2 séries de retouches par vidéo. Livraison sous 72 h."},
      long:{name:"Vidéo longue",price:70,detail:"1 vidéo de 5 à 10 min, montage complet, mixage simple et sous-titres. 2 séries de retouches. Livraison sous 7 jours ouvrés."}
    };
    var estimate=document.getElementById("estimate");
    var estimateName=document.getElementById("estimateName");
    var estimateDetail=document.getElementById("estimateDetail");
    var estimatePrice=document.getElementById("estimatePrice");
    var radios=Array.prototype.slice.call(form.querySelectorAll('input[name="plan"]'));
    function selectedPlan(){var checked=form.querySelector('input[name="plan"]:checked');return checked?checked.value:"short";}
    function updateEstimate(bump){
      var plan=plans[selectedPlan()]||plans.short;
      if(estimateName)estimateName.textContent=plan.name;
      if(estimateDetail)estimateDetail.textContent=plan.detail;
      if(estimatePrice)estimatePrice.textContent=String(plan.price);
      if(bump&&estimate&&!reduce){
        estimate.classList.remove("is-bumping");
        void estimate.offsetWidth;
        estimate.classList.add("is-bumping");
      }
    }
    radios.forEach(function(radio){radio.addEventListener("change",function(){updateEstimate(true);});});
    updateEstimate(false);

    document.querySelectorAll("[data-plan]").forEach(function(link){
      link.addEventListener("click",function(e){
        e.preventDefault();
        var value=link.getAttribute("data-plan");
        var radio=form.querySelector('input[name="plan"][value="'+value+'"]');
        if(radio){radio.checked=true;updateEstimate(true);}
        var brief=document.getElementById("brief");
        if(brief)brief.scrollIntoView({behavior:reduce?"auto":"smooth",block:"start"});
        window.setTimeout(function(){if(radio)radio.focus({preventScroll:true});},reduce?0:520);
      });
    });

    function fieldValue(id){var el=document.getElementById(id);return el?String(el.value||"").trim():"";}
    function buildMessage(){
      var plan=plans[selectedPlan()]||plans.short;
      var name=fieldValue("firstName");
      var activity=fieldValue("activity");
      var link=fieldValue("rushesLink");
      var deadline=fieldValue("deadline")||"Dès que possible";
      var notes=fieldValue("projectNotes");
      var lines=[];
      lines.push("Bonjour Lucas,");
      lines.push("");
      lines.push("Je souhaite un montage : "+plan.name+" ("+plan.price+" €).");
      lines.push("");
      lines.push("Prénom ou nom de l’activité : "+(name||"à compléter"));
      if(activity)lines.push("Activité : "+activity);
      lines.push("Lien vers les rushes : "+(link||"à ajouter"));
      lines.push("Échéance souhaitée : "+deadline);
      lines.push("");
      lines.push("Le projet :");
      lines.push(notes||"à préciser");
      lines.push("");
      lines.push("Merci d’avance,");
      lines.push(name||"[votre prénom]");
      return lines.join("\n");
    }
    function buildSubject(){
      var plan=plans[selectedPlan()]||plans.short;
      var name=fieldValue("firstName");
      return "Brief montage — "+plan.name+(name?" — "+name:"");
    }
    form.addEventListener("submit",function(e){
      e.preventDefault();
      if(!form.checkValidity()){form.reportValidity();return;}
      var href="mailto:lucasdefachelledewilde@gmail.com?subject="+encodeURIComponent(buildSubject())+"&body="+encodeURIComponent(buildMessage());
      window.location.href=href;
      showToast("Votre messagerie s’ouvre avec le brief prérempli.");
    });
    var copyBrief=document.getElementById("copyBrief");
    if(copyBrief){
      copyBrief.addEventListener("click",function(){
        copyText(buildMessage()).then(function(){showToast("Brief copié dans le presse-papiers.");}).catch(function(){showToast("Copie impossible ici : écrivez directement à Lucas.");});
      });
    }
  }

  /* Une seule question ouverte dans la FAQ */
  var faqs=Array.prototype.slice.call(document.querySelectorAll(".faq-item"));
  faqs.forEach(function(item){
    item.addEventListener("toggle",function(){
      if(item.open){faqs.forEach(function(other){if(other!==item)other.open=false;});}
    });
  });


  /* =========================================================
     V4 — Curseur, particules, relief, colorimétrie et plein écran
     ========================================================= */
  var studioCard=document.querySelector(".studio-card");

  /* Curseur lumineux avec libellé contextuel et onde au clic */
  if(finePointer&&!reduce){
    var aura=document.getElementById("cursorAura");
    var auraLabel=document.getElementById("cursorAuraLabel");
    if(aura){
      var auraTargetX=-100,auraTargetY=-100,auraDrawX=-100,auraDrawY=-100,auraVisible=false,auraFrame=null;
      var drawAura=function(){
        auraDrawX+=(auraTargetX-auraDrawX)*.24;
        auraDrawY+=(auraTargetY-auraDrawY)*.24;
        aura.style.transform="translate3d("+auraDrawX.toFixed(2)+"px,"+auraDrawY.toFixed(2)+"px,0)";
        if(auraVisible)auraFrame=requestAnimationFrame(drawAura);else auraFrame=null;
      };
      document.addEventListener("pointermove",function(e){
        auraTargetX=e.clientX;auraTargetY=e.clientY;
        if(!auraVisible){auraVisible=true;auraDrawX=auraTargetX;auraDrawY=auraTargetY;aura.classList.add("is-visible");drawAura();}
      },{passive:true});
      var hideAura=function(){auraVisible=false;if(auraFrame){cancelAnimationFrame(auraFrame);auraFrame=null;}aura.classList.remove("is-visible","is-down");};
      document.documentElement.addEventListener("pointerleave",hideAura);
      window.addEventListener("blur",hideAura);
      var hoverLabels=[
        [".plan-btn","Choisir"],[".nav-cta","Projet"],[".btn-primary","Projet"],[".btn-dark","Brief"],[".btn-ghost","Voir"],
        [".mode-btn","Ambiance"],["#demoSpeed","Vitesse"],["#demoExpand","Écran"],["#demoToggle","Lire"],[".clip","Scène"],
        [".grade-preset","Style"],["#gradeLight","Lumière"],["#gradeContrast","Contraste"],["#gradeColor","Couleur"],
        ["#compareSlider","Glisser"],["#compare","Glisser"],[".grade-control","Régler"],[".copy-btn","Copier"],[".copy-brief","Copier"],
        [".to-top","Haut"],[".faq-item summary","Ouvrir"],[".mobile-menu a","Voir"],["a","Voir"],["button","Cliquer"]
      ];
      document.addEventListener("pointerover",function(e){
        if(!e.target||typeof e.target.closest!=="function")return;
        var label="";
        for(var i=0;i<hoverLabels.length;i++){
          if(e.target.closest(hoverLabels[i][0])){label=hoverLabels[i][1];break;}
        }
        if(label){if(auraLabel)auraLabel.textContent=label;aura.classList.add("has-label");}
        else{aura.classList.remove("has-label");if(auraLabel)auraLabel.textContent="";}
      },{passive:true});
      var makeBurst=function(x,y){
        var burst=document.createElement("span");
        burst.className="click-burst";
        burst.style.left=x+"px";burst.style.top=y+"px";burst.setAttribute("aria-hidden","true");
        document.body.appendChild(burst);
        var gone=false;
        var clean=function(){if(gone)return;gone=true;if(burst.parentNode)burst.parentNode.removeChild(burst);};
        burst.addEventListener("animationend",clean,{once:true});
        window.setTimeout(clean,900);
      };
      document.addEventListener("pointerdown",function(e){
        aura.classList.add("is-down");
        if(e.pointerType!=="mouse"||e.button===0)makeBurst(e.clientX,e.clientY);
      },{passive:true});
      document.addEventListener("pointerup",function(){aura.classList.remove("is-down");},{passive:true});
      document.addEventListener("pointercancel",function(){aura.classList.remove("is-down");},{passive:true});
    }
  }

  /* Héros : constellation de particules qui suit le pointeur et éclats au clic */
  if(finePointer&&!reduce&&heroHome){
    var fxCanvas=document.getElementById("heroFx");
    var fxContext=fxCanvas&&fxCanvas.getContext?fxCanvas.getContext("2d"):null;
    if(fxCanvas&&fxContext){
      var fxWidth=1,fxHeight=1,fxParticles=[],fxPointer={x:-9999,y:-9999,on:false},fxRunning=false,fxFrame=null,fxLast=0,fxVisible=true;
      var fxColors=[[111,140,255],[215,255,82],[255,90,54],[170,190,255],[255,255,255]];
      var fxResize=function(){
        var rect=heroHome.getBoundingClientRect();
        fxWidth=Math.max(1,rect.width);fxHeight=Math.max(1,rect.height);
        var dpr=Math.min(2,window.devicePixelRatio||1);
        fxCanvas.width=Math.round(fxWidth*dpr);fxCanvas.height=Math.round(fxHeight*dpr);
        fxContext.setTransform(dpr,0,0,dpr,0,0);
      };
      var fxSpawn=function(total){
        fxParticles=[];
        for(var i=0;i<total;i++){
          fxParticles.push({x:Math.random()*fxWidth,y:Math.random()*fxHeight,vx:(Math.random()-.5)*.34,vy:(Math.random()-.5)*.34,r:.9+Math.random()*2.1,type:Math.random()>.72?1:0,c:fxColors[i%fxColors.length],phase:Math.random()*Math.PI*2,rot:Math.random()*Math.PI,burst:false,life:1,decay:0});
        }
      };
      fxResize();
      fxSpawn(Math.round(Math.min(82,Math.max(46,fxWidth/18))));
      var fxExplode=function(x,y){
        for(var i=0;i<16;i++){
          var angle=Math.random()*Math.PI*2,speed=1.1+Math.random()*2.9;
          fxParticles.push({x:x,y:y,vx:Math.cos(angle)*speed,vy:Math.sin(angle)*speed,r:1.1+Math.random()*2.3,type:Math.random()>.35?1:0,c:fxColors[Math.floor(Math.random()*fxColors.length)],phase:Math.random()*6.28,rot:Math.random()*Math.PI,burst:true,life:1,decay:.018+Math.random()*.019});
        }
      };
      var fxDraw=function(step,now){
        fxContext.clearRect(0,0,fxWidth,fxHeight);
        var i,p,dx,dy,dist,alpha;
        for(i=fxParticles.length-1;i>=0;i--){
          p=fxParticles[i];
          if(p.burst){
            p.life-=p.decay*step;p.x+=p.vx*step;p.y+=p.vy*step;p.vx*=.978;p.vy*=.978;p.vy+=.018*step;p.rot+=.06*step;
            if(p.life<=0){fxParticles.splice(i,1);continue;}
          }else{
            if(fxPointer.on){
              dx=fxPointer.x-p.x;dy=fxPointer.y-p.y;dist=Math.sqrt(dx*dx+dy*dy);
              if(dist>1&&dist<235){
                var pull=(1-dist/235)*.024*step;
                p.vx+=dx/dist*pull;p.vy+=dy/dist*pull;
                if(dist<42){p.vx-=dx/dist*.085*step;p.vy-=dy/dist*.085*step;}
              }
            }
            p.vx*=.993;p.vy*=.993;
            var speed=Math.sqrt(p.vx*p.vx+p.vy*p.vy);
            if(speed>.72){p.vx=p.vx/speed*.72;p.vy=p.vy/speed*.72;}
            if(speed<.035){p.vx+=(Math.random()-.5)*.018;p.vy+=(Math.random()-.5)*.018;}
            p.x+=p.vx*step;p.y+=p.vy*step;
            if(p.x<-18)p.x=fxWidth+18;if(p.x>fxWidth+18)p.x=-18;
            if(p.y<-18)p.y=fxHeight+18;if(p.y>fxHeight+18)p.y=-18;
            p.rot+=p.vx*.003*step;
          }
        }
        fxContext.lineWidth=.72;
        for(i=0;i<fxParticles.length;i++){
          p=fxParticles[i];
          for(var q=i+1;q<fxParticles.length;q++){
            var o=fxParticles[q];dx=p.x-o.x;dy=p.y-o.y;dist=dx*dx+dy*dy;
            if(dist<112*112){
              var maxA=p.burst||o.burst ? .24 : .15;
              alpha=(1-Math.sqrt(dist)/112)*maxA*Math.min(1,p.life)*Math.min(1,o.life);
              fxContext.strokeStyle="rgba(125,150,255,"+alpha.toFixed(3)+")";
              fxContext.beginPath();fxContext.moveTo(p.x,p.y);fxContext.lineTo(o.x,o.y);fxContext.stroke();
            }
          }
          if(fxPointer.on){
            dx=p.x-fxPointer.x;dy=p.y-fxPointer.y;dist=Math.sqrt(dx*dx+dy*dy);
            if(dist<165){alpha=(1-dist/165)*.2*Math.min(1,p.life);fxContext.strokeStyle="rgba(215,255,82,"+alpha.toFixed(3)+")";fxContext.beginPath();fxContext.moveTo(p.x,p.y);fxContext.lineTo(fxPointer.x,fxPointer.y);fxContext.stroke();}
          }
        }
        for(i=0;i<fxParticles.length;i++){
          p=fxParticles[i];
          var pulse=p.burst?p.life:(.55+.28*Math.sin(p.phase+now*.0014));
          fxContext.globalAlpha=Math.max(0,Math.min(1,pulse));
          fxContext.fillStyle="rgb("+p.c[0]+","+p.c[1]+","+p.c[2]+")";
          if(p.type===1){
            fxContext.save();fxContext.translate(p.x,p.y);fxContext.rotate(p.rot);fxContext.fillRect(-p.r*1.9,-p.r*.42,p.r*3.8,p.r*.84);fxContext.restore();
          }else{
            fxContext.beginPath();fxContext.arc(p.x,p.y,p.r,0,Math.PI*2);fxContext.fill();
          }
        }
        fxContext.globalAlpha=1;
      };
      var fxLoop=function(ts){
        if(!fxRunning)return;
        if(!fxLast)fxLast=ts;
        var step=Math.min(2.2,Math.max(.2,(ts-fxLast)/16.667));fxLast=ts;
        fxDraw(step,ts);fxFrame=requestAnimationFrame(fxLoop);
      };
      var fxStart=function(){if(fxRunning||document.hidden)return;fxRunning=true;fxLast=0;fxFrame=requestAnimationFrame(fxLoop);};
      var fxStop=function(){fxRunning=false;if(fxFrame)cancelAnimationFrame(fxFrame);fxFrame=null;fxLast=0;};
      fxStart();
      window.addEventListener("resize",function(){fxResize();},{passive:true});
      heroHome.addEventListener("pointermove",function(e){
        var rect=heroHome.getBoundingClientRect();fxPointer.x=e.clientX-rect.left;fxPointer.y=e.clientY-rect.top;fxPointer.on=true;
      },{passive:true});
      heroHome.addEventListener("pointerleave",function(){fxPointer.on=false;fxPointer.x=-9999;fxPointer.y=-9999;});
      heroHome.addEventListener("pointerdown",function(e){
        if(e.pointerType==="mouse"&&e.button!==0)return;
        var rect=heroHome.getBoundingClientRect();fxExplode(e.clientX-rect.left,e.clientY-rect.top);
      },{passive:true});
      if("IntersectionObserver" in window){
        var fxObserver=new IntersectionObserver(function(entries){fxVisible=entries[0].isIntersecting;if(fxVisible)fxStart();else fxStop();},{threshold:.02});
        fxObserver.observe(heroHome);
      }
      document.addEventListener("visibilitychange",function(){if(document.hidden)fxStop();else if(fxVisible)fxStart();});
    }
  }

  /* Parallaxe légère du studio quand le pointeur traverse le héros */
  if(finePointer&&!reduce&&heroHome&&studioCard){
    var studioFrame=null,studioPx=0,studioPy=0;
    heroHome.addEventListener("pointermove",function(e){
      if(document.fullscreenElement)return;
      var rect=heroHome.getBoundingClientRect();
      studioPx=Math.max(-1,Math.min(1,((e.clientX-rect.left)/rect.width)*2-1));
      studioPy=Math.max(-1,Math.min(1,((e.clientY-rect.top)/rect.height)*2-1));
      if(studioFrame)return;
      studioFrame=requestAnimationFrame(function(){
        studioCard.style.setProperty("--studio-ry",(studioPx*2.3).toFixed(2)+"deg");
        studioCard.style.setProperty("--studio-rx",(-studioPy*1.55).toFixed(2)+"deg");
        studioFrame=null;
      });
    },{passive:true});
    heroHome.addEventListener("pointerleave",function(){studioCard.style.setProperty("--studio-ry","0deg");studioCard.style.setProperty("--studio-rx","0deg");});
  }

  /* Cartes en relief 3D, reflet mobile et boutons magnétiques */
  if(finePointer&&!reduce){
    Array.prototype.forEach.call(document.querySelectorAll(".plan, .trust-card"),function(card){
      var glare=document.createElement("span");glare.className="card-glare";glare.setAttribute("aria-hidden","true");card.appendChild(glare);
      card.addEventListener("pointermove",function(e){
        var rect=card.getBoundingClientRect();
        var nx=(e.clientX-rect.left)/rect.width-.5,ny=(e.clientY-rect.top)/rect.height-.5;
        card.classList.add("is-tilting");
        card.style.transform="perspective(950px) rotateX("+(-ny*5).toFixed(2)+"deg) rotateY("+(nx*6).toFixed(2)+"deg) translateY(-4px)";
        card.style.setProperty("--mx",(e.clientX-rect.left)+"px");card.style.setProperty("--my",(e.clientY-rect.top)+"px");
        card.style.setProperty("--gx",(e.clientX-rect.left)+"px");card.style.setProperty("--gy",(e.clientY-rect.top)+"px");
      },{passive:true});
      card.addEventListener("pointerleave",function(){
        card.classList.remove("is-tilting");card.style.transform="";card.style.removeProperty("--gx");card.style.removeProperty("--gy");
      });
    });
    Array.prototype.forEach.call(document.querySelectorAll(".btn, .plan-btn, .nav-cta"),function(button){
      button.addEventListener("pointermove",function(e){
        var rect=button.getBoundingClientRect();
        var mx=((e.clientX-rect.left)/rect.width-.5)*8,my=((e.clientY-rect.top)/rect.height-.5)*6;
        button.style.transform="translate3d("+mx.toFixed(1)+"px,"+(my-2).toFixed(1)+"px,0)";
      },{passive:true});
      button.addEventListener("pointerleave",function(){button.style.transform="";});
    });
  }

  /* Plein écran de la salle de montage */
  var demoExpand=document.getElementById("demoExpand");
  if(demoExpand&&studioCard){
    if(!(document.fullscreenEnabled&&typeof studioCard.requestFullscreen==="function")){
      demoExpand.hidden=true;demoExpand.style.display="none";
    }else{
      demoExpand.addEventListener("click",function(){
        if(document.fullscreenElement===studioCard){document.exitFullscreen();return;}
        var ask=studioCard.requestFullscreen();
        if(ask&&ask.catch)ask.catch(function(){showToast("Le plein écran n’est pas disponible ici.");});
      });
      document.addEventListener("fullscreenchange",function(){
        var on=document.fullscreenElement===studioCard;
        demoExpand.setAttribute("aria-label",on?"Quitter le plein écran":"Afficher la démonstration en plein écran");
        demoExpand.setAttribute("title",on?"Quitter le plein écran":"Plein écran");
        demoExpand.classList.toggle("is-on",on);
        if(on&&studioCard){studioCard.style.setProperty("--studio-ry","0deg");studioCard.style.setProperty("--studio-rx","0deg");}
      });
    }
  }

  /* Laboratoire de colorimétrie : styles prêts à l’emploi + réglages fins */
  var gradeLab=document.getElementById("gradeLab");
  if(gradeLab&&compare){
    var gLight=document.getElementById("gradeLight"),gContrast=document.getElementById("gradeContrast"),gColor=document.getElementById("gradeColor");
    var gLightOut=document.getElementById("gradeLightOut"),gContrastOut=document.getElementById("gradeContrastOut"),gColorOut=document.getElementById("gradeColorOut");
    var gPresets=Array.prototype.slice.call(gradeLab.querySelectorAll(".grade-preset"));
    var gSigned=function(v){return (v>0?"+":"")+v;};
    var gApply=function(light,contrast,color,activePreset){
      light=Math.max(-35,Math.min(35,parseInt(light,10)||0));
      contrast=Math.max(-35,Math.min(35,parseInt(contrast,10)||0));
      color=Math.max(-45,Math.min(55,parseInt(color,10)||0));
      if(gLight)gLight.value=String(light);if(gContrast)gContrast.value=String(contrast);if(gColor)gColor.value=String(color);
      if(gLightOut)gLightOut.textContent=gSigned(light);if(gContrastOut)gContrastOut.textContent=gSigned(contrast);if(gColorOut)gColorOut.textContent=gSigned(color);
      compare.style.setProperty("--grade-b",(1+light/100).toFixed(3));
      compare.style.setProperty("--grade-c",(1+contrast/100).toFixed(3));
      compare.style.setProperty("--grade-s",(1+color/100).toFixed(3));
      gradeLab.classList.toggle("is-custom",light!==0||contrast!==0||color!==0);
      gPresets.forEach(function(btn){
        var on=!!activePreset&&btn===activePreset;
        btn.classList.toggle("is-active",on);btn.setAttribute("aria-pressed",on?"true":"false");
      });
    };
    var gManual=function(){
      var l=parseInt(gLight.value,10)||0,c=parseInt(gContrast.value,10)||0,s=parseInt(gColor.value,10)||0;
      var matched=null;
      gPresets.forEach(function(btn){if(btn.getAttribute("data-grade")===l+","+c+","+s)matched=btn;});
      gApply(l,c,s,matched);
    };
    if(gLight)gLight.addEventListener("input",gManual);
    if(gContrast)gContrast.addEventListener("input",gManual);
    if(gColor)gColor.addEventListener("input",gManual);
    gPresets.forEach(function(btn){
      btn.addEventListener("click",function(){
        var vals=(btn.getAttribute("data-grade")||"0,0,0").split(",");
        gApply(vals[0],vals[1],vals[2],btn);
      });
    });
    gApply(0,0,0,gPresets[0]||null);
  }

  /* Bouton de retour en haut */
  var toTop=document.getElementById("toTop");
  if(toTop){
    var topFrame=null;
    var updateTop=function(){
      topFrame=null;var show=window.scrollY>640;
      toTop.classList.toggle("is-visible",show);toTop.setAttribute("aria-hidden",show?"false":"true");toTop.tabIndex=show?0:-1;
    };
    window.addEventListener("scroll",function(){if(!topFrame)topFrame=requestAnimationFrame(updateTop);},{passive:true});
    updateTop();
    toTop.addEventListener("click",function(e){
      if(reduce)return;
      e.preventDefault();window.scrollTo({top:0,behavior:"smooth"});
    });
  }

})();
