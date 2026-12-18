shader_type spatial;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float fields = texture(noise_tex, p*.0037).r;
	float grain = texture(noise_tex, p*.089).r;
	float clusters = texture(noise_tex, p*.013).r;
	float ice = smoothstep(92.,175.,-p.y+42.*fields);
	float city = smoothstep(175.,255.,-p.x+29.*fields);

	// Broad curved mowing stripes read from the air. Fade the small flower
	// flecks at grazing angles so the field stays quiet while driving.
	float stripe = sin(.21*p.x+.17*p.y+2.4*sin(.026*p.x)+3.*fields);
	float bands = smoothstep(-.14,.14,stripe);
	vec3 garden = mix(vec3(.035,.235,.082),vec3(.48,.79,.063),smoothstep(.12,.87,fields));
	garden *= .84+.17*bands+.08*clusters;
	float meadow = smoothstep(.48,.72,clusters);
	float petals = smoothstep(.71,.8,grain)*(1.-smoothstep(.08,.8,length(fwidth(p))));
	garden = mix(garden,mix(vec3(1.,.44,.15),vec3(1.,.94,.63),bands),meadow*petals);

	float drift = smoothstep(.4,.68,clusters+.06*stripe);
	vec3 snow = mix(vec3(.29,.54,.88),vec3(.98,.99,1.),fields*.76+drift*.24);
	// Inlaid plaza tiles under the Riviera palms.
	vec2 tile = vec2(p.x+p.y,p.y-p.x)*.125;
	vec2 seam = abs(fract(tile)-.5);
	float glow = smoothstep(.46,.49,max(seam.x,seam.y))*(1.-smoothstep(.07,.4,length(fwidth(tile))));
	vec3 dusk = mix(vec3(.021,.04,.137),vec3(.21,.19,.39),fields);
	dusk += glow*vec3(.08,.16,.29);
	vec3 c = mix(mix(garden,snow,ice),dusk,city);
	float hub = length(p);
	c = mix(vec3(.36,.27,.18)+.14*step(.86,cos(hub*1.7)),c,smoothstep(9.,16.,hub));
	ALBEDO = c*(.88+.22*grain);
	ROUGHNESS = .84;
}
