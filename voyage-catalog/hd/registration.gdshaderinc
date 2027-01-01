// Paint-space registration for the Ningbo study. The two materials sample
// exactly the same texels. The engine still walks its own, untouched grid.
vec2 atlas_point(vec2 p){
    float x=p.x, y=p.y;
    float facade=smoothstep(347.,377.,y)*(1.-smoothstep(523.,715.,y));
    // Bring the porcelain, trading stock and the yard's poles inside their
    // corresponding MD walls. Preserve door centres and the two main roads.
    p.x+=facade*25.*smoothstep(343.,471.,x)*(1.-smoothstep(471.,573.,x));
    p.x+=38.*smoothstep(903.,1017.,x)*(1.-smoothstep(1017.,1147.,x))
           *smoothstep(456.,575.,y)*(1.-smoothstep(777.,935.,y));
    // Paint dry ground all the way to the MD shoreline. Feather the beach
    // on either side of the inn and yard, leaving the actual walls anchored.
    // Keep complete horizontal runs beneath the inn, the shipwright,
    // the customs office and its approach. Absorb the lateral compression
    // in the free beach between buildings and outside the cut-stone steps.
    float spine=smoothstep(292.,374.,x)*(1.-smoothstep(861.,956.,x));
    float extremity=1.-smoothstep(5.,106.,x)+smoothstep(1092.,1247.,x);
    float skew=mix(778.,517.,extremity);
    float rise=smoothstep(skew,mix(888.,726.,extremity),y);
    float approach=smoothstep(919.,1027.,y);
    float settle=43.*smoothstep(913.,1058.,y);
    float amount=max(35.*rise,settle);
    p.y-=mix(amount,43.*approach,spine);
    return p;
}
