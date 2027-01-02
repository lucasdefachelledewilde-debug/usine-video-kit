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
      var next=progress+(delta/1000)*(100/28);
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
})();