// Optional sailing studies. Scale is in chart cells, not screen pixels.
// Heights are sampled on both sides of each hand-painted ridge. Only the
// light-facing shoulder receives the thin line, with gaps along its length.
uniform int passage=0;

vec4 nib_wash(vec2 q, float t, vec4 dye, float force){
    vec2 key=floor(q);
    vec2 uv=fract(q)-.5;
    vec4 pen=textureLod(flecks,(key+vec2(93.5,24.5))/256.,0.);
    // Crossings from one cell to a neighbour die in the paper.
    float bend=(pen.r-.49)*.18;
    float u=(uv.x+.044*(pen.y-.45))*(2.28+1.53*pen.z);
    float turn0=6.283*pen.x+t*(.71+.32*pen.y);
    float w=sin(turn0-2.59*u);
    float v=uv.y+.147*(pen.a-.48)+(.063+.069*pen.r)*(1.-u*u);
    v+=bend*u+.018*w+.017*sin(8.0*u+4.2*pen.g)+.062*(dye.a-.48);
    float life=smoothstep(.13,.72,.45*pen.b+.29*dye.b+.225*w+.093*force);
    float broken=.37+.63*smoothstep(.19,.78,dye.g+.092*w);
    float end=(1.-smoothstep(.22,1.,abs(u)))*(1.-smoothstep(.35,.49,abs(uv.y)));
    float tuft=life*end;
    float thin=band(v,10.4+2.05*pen.z)*tuft*broken;
    float facet=band(v+.052,4.82)*end*(.34+.53*life);
    float shadow=band(v-.085,5.41)*end*(.31+.66*life);
    float gold=thin*smoothstep(.51,.87,pen.b*.43+dye.r*.32+life*.25);
    return vec4(thin,facet,shadow,gold);
}

vec3 watch_water(vec2 p,float t,float depth,float bay,float cliff,float veil){
    bool quiet=passage==1;
    bool sunlit=passage==2;
    float force=clamp(easesea,0.,1.);
    vec2 windstep=ripple_offset*(quiet?.94:(sunlit?1.33:1.72));
    vec2 drift=vec2(.011,-.035)*t;
    vec4 bank=grain(p*vec2(.137,.272)+vec2(7.9,.6));
    vec4 wash=grain(p*vec2(.442,.677)+drift);
    vec4 dune=grain((p-windstep*.347)*vec2(.73,1.34)+drift*1.57);
    vec4 ripple=grain((p-windstep*.5)*vec2(2.76,6.17)+drift*2.99);
    vec4 salt=grain((p-.82*windstep)*vec2(7.73,12.14)-vec2(.044,.216)*t);
    float pocket=.38*bank.x+.34*bank.w+.28*dune.z;
    float harbor=clamp(1.79*bay-.34*cliff,0.,1.);
    float strip=(1.12+1.92*harbor+.368*harbor*harbor)*(.68+.52*pocket+.21*wash.b-.18*cliff);
    float reef=1.-smoothstep(-.18,strip,depth);
    float sand=1.-smoothstep(-.09,.42+.39*harbor,depth);
    float inlet=smoothstep(.31,8.46,depth-(pocket-.4)*3.5-harbor*.75);
    float blue=smoothstep(5.,29.,depth+2.4*bank.w+1.4*wash.b);
    float littoral=smoothstep(.04,1.88,depth);
    vec3 jade=quiet?vec3(.166,.563,.574):(sunlit?vec3(.136,.657,.605):vec3(.139,.564,.568));
    vec3 channel=quiet?vec3(.052,.382,.578):(sunlit?vec3(.027,.436,.646):vec3(.032,.389,.587));
    vec3 outer0=quiet?vec3(.039,.326,.523):(sunlit?vec3(.029,.314,.609):vec3(.033,.286,.546));
    vec3 abyss=quiet?vec3(.035,.284,.478):(sunlit?vec3(.050,.241,.537):vec3(.041,.214,.464));
    vec3 body=mix(mix(channel,outer0,inlet),abyss,blue);
    body=mix(body,jade,reef*(.78+.179*pocket));
    body=mix(body,vec3(.598,.756,.543),sand*(.37+.26*pocket));
    // Broad cool shadow washed over the pigment, before finer marks.
    float sh=.36*(bank.g-.5)+.47*(bank.a-.5)+.17*(wash.r-.47);
    float shade=smoothstep(.33,.778,veil+.18*(wash.r-.5));
    body+=vec3(.026,.138,.141)*sh;
    body*=1.+((quiet?.040:.063)-(quiet?.10:.168)*shade)*vec3(.73,.97,1.);
    vec3 paper=half_tone(p/vec2(24.827586,17.67442),.74);
    vec3 dry=clamp(paper-vec3(.053,.337,.546),vec3(-.135),vec3(.32));
    body+=dry*(quiet?.142:(sunlit?.211:.158))*(.46+.54*littoral);
    // Moving ridges stay in chart coordinates. Smooth wind phases are
    // integrated by the game, never multiplied by a sudden new bearing.
    // Short-period seas break into cross-wave packets. Each packet carries a
    // different length, azimuth and rate; a soft envelope avoids parallel rows.
    vec2 quilt=p+vec2(.31*sin(.383*p.y+.362*p.x+.13*t)+.18*(wash.g-.5),
                     .21*sin(.53*p.x-.51*p.y-.142*t)+.19*(dune.b-.5)+.098*sin(.51*p.x+.179*t));
    vec2 folds=quilt-(quiet?.33:.57)*windstep;
    float lively=quiet?.61:(sunlit?.913:1.);
    float ph=t*(.66+.37*lively);
    float wave1=dot(folds,vec2(.89,2.17))+1.431*wash.r+.57*dune.a-ph*.904;
    float wave2=dot(folds,vec2(-1.297,3.93))+2.56*wash.a+.978*dune.b-ph*1.292;
    float wave3=dot(folds,vec2(.213,5.22))+1.61*wash.g+1.33*dune.a-ph*1.61;
    float wave4=dot(folds,vec2(2.54,4.74))+2.987*wash.b+.832*dune.g-ph*1.14;
    vec4 seas=vec4(wave1,wave2,wave3,wave4);
    vec4 rolls=vec4(.24+.46*wash.y,.39+.33*bank.y,.11+.39*dune.g,.43-.28*dune.g);
    rolls.x+=quiet?-.06:(sunlit?-.11:.233);
    rolls.y-=quiet?.065:(sunlit?.03:.11);
    rolls.z+=sunlit?.155:.045;
    float f=dot(rolls,sin(seas))+.67*(ripple.g-.5)+.46*(dune.g-.5);
    float l=dot(rolls,cos(seas))+.31*(ripple.r-.5);
    float slash=(smoothstep(-.135,.227,f)-.46)*(.37+.86*abs(l));
    float value=.25*f+.28*slash+.122*l+.28*(dune.b-.5)+.32*(salt.g-.5);
    vec2 brush_pos=folds*vec2(1.22,3.4)+.44*(dune.rg-.5);
    vec4 chip=grain(brush_pos+vec2(.017,-.377)*ph);
    float drytone=(chip.b-.5)*.49+.38*(ripple.w-.5)+.37*(salt.g-.5);
    body+=vec3(.026,.119,.108)*(value+.24*drytone)*(.64+.45*force)*lively*(.46+.54*littoral);
    vec2 warp=(ripple.xy-.5)*vec2(.062,.055)+(wash.rg-.5)*vec2(.41,.37);
    vec2 q1=turn(quilt-.43*windstep-vec2(.024,.147)*ph,.173)*vec2(.383,1.04)+warp;
    vec2 q2=turn(.75*quilt+.25*p-.81*windstep-vec2(-.043,.13)*ph,-.183)*vec2(.706,1.793)+.61*warp+vec2(14.,37.);
    vec4 slip=nib_wash(q1,ph,ripple,force);
    vec4 knit=nib_wash(q2,ph*1.21,salt,force);
    vec4 lines=slip+knit*(quiet?.58:(sunlit?.775:.687));
    float glaze=(.48+.52*littoral)*(.81+.45*force);
    vec3 mint=quiet?vec3(.395,.739,.851):(sunlit?vec3(.473,.857,.921):vec3(.407,.754,.869));
    float foil=lines.x*(quiet?.365:.51)+lines.y*.138;
    float beyond=smoothstep(.24,1.87,depth);
    float shine=smoothstep(.395,.828,.42*dune.r+.43*chip.g+.15*salt.r);
    float brush=pow(smoothstep(.16,.829,ripple.g*.55+salt.g*.45),2.)*beyond;
    float pepper=band(sin(wave4*1.417+.66*salt.r-.79*t),2.71)*brush;
    float ridge=band(f-.397,2.345)*smoothstep(.015,1.47,l);
    float sunny=smoothstep(.10,.73,l)*smoothstep(.13,.746,f);
    float shed=smoothstep(.34,.885,chip.a*.42+salt.r*.32+dune.r*.26);
    if(quiet){
        // Diffuse sky, lifted deep-water values and fewer flecks. Fine
        // cross-hatching is retained even in calm weather.
        float glade=smoothstep(.21,.716,.54*dune.b+.46*bank.r);
        body+=dry*(.111+.102*glade);
        body+=vec3(.031,.074,.089)*drytone;
        body=mix(body,mint,min(.63,glaze*(foil*(.64+.48*glade)+.059*sunny+.132*ridge*shine)));
        body*=1.-vec3(.14,.151,.101)*(lines.z*glaze);
        body=mix(body,BONE,(lines.w*.194+pepper*sunny*.135)*glaze);
    }else if(sunlit){
        // Light refracted through sunlit Mediterranean blue. Only a handful
        // of facets are warm enough to look silvery against the spray.
        float ray=smoothstep(.14,.67,f+.41*drytone)*smoothstep(.12,1.08,l);
        float flick=smoothstep(.59,.968,.41*ripple.a+.34*salt.g+.25*dune.b+.107*ray);
        vec3 raylight=mix(vec3(.508,.841,.78),vec3(.133,.595,.793),inlet);
        body+=dry*(.157+.146*shine);
        body+=vec3(.052,.099,.088)*drytone;
        body=mix(body,raylight,(.6*sunny+.38*ridge)*(.11+.181*shine)*littoral);
        body*=1.-vec3(.206,.265,.139)*lines.z*glaze;
        body=mix(body,mint,min(.78,(foil+.106*ray*flick+.13*ridge)*glaze));
        float warm=pepper*sunny*.71+ray*flick*(.13+.481*shed);
        body=mix(body,vec3(.991,.983,.826),min(.69,(.343*lines.w+warm)*glaze));
    }else{
        // Under an approaching crest a narrow cool face is visible, then
        // a brighter broken crest, then the leeward line reappears.
        float mass=sin(wave1)+.674*sin(wave2)+.37*cos(wave4)+.413*drytone;
        float curl=band(mass-.536,2.01)*smoothstep(.06,1.03,l);
        float lane=smoothstep(.32,.742,.55*ripple.b+.26*dune.g+.19*wash.r);
        float feather=band(mass-.516,4.18)*lane*smoothstep(.062,1.02,l);
        float lee=band(mass+.054,1.53)*smoothstep(.13,1.02,l);
        body+=dry*(.189+.047*shine);
        body+=vec3(.016,.104,.096)*drytone;
        body*=1.-vec3(.17,.26,.181)*(lines.z+.473*lee+.401*ridge)*glaze;
        body=mix(body,mint,min(.74,glaze*(foil+curl*(.084+.213*lane)+ridge*.089)));
        body=mix(body,BONE,min(.64,glaze*(.288*lines.w+feather*(.19+.205*force)+ridge*pepper*.306)));
    }
    if(traces && wind_force>=5. && depth>.53){
        float gust=silken_wind(p,t)*smoothstep(.17,.72,t-changed_at);
        body=mix(body,vec3(.61,.864,.955),(quiet?.17:.25)*gust*force*smoothstep(.53,2.4,depth));
    }
    return body;
}
