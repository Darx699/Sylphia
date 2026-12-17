shader_type canvas_item;
render_mode unshaded;

// Full-resolution jacket and a defocused copy of the same art.
// A soft mask keeps the title legible even with white cover artwork.
uniform sampler2D album : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D previous : source_color, filter_linear_mipmap, repeat_disable;
uniform float blend_amount = 1.0;
uniform float detail = 1.0;
uniform bool frosted = false;
uniform float darkness = 0.0;
uniform vec2 viewport_size = vec2(1280.0,720.0);
uniform float ui_scale = 1.0;

vec3 jacket(vec2 p, float mip) {
    vec3 now = textureLod(album, p, mip).rgb;
    if (blend_amount > 0.999) { return now; }
    return mix(textureLod(previous,p,mip).rgb,now,blend_amount);
}
void fragment() {
    vec2 p = (UV-.5)*viewport_size/ui_scale+vec2(640.,360.);
    vec2 uv = (p - vec2(889.,270.)) / 600. + .5;
    vec2 spread = UV*vec2(.79,.66)+vec2(.11,.12);
    vec3 haze = jacket(spread,5.3) * .46 + jacket(spread,6.6) * .54;
    float lum = dot(haze,vec3(.2126,.7152,.0722));
    vec3 ink = vec3(.035,.041,.067);
    vec3 wash = haze*.38 + (haze-vec3(lum))*.14;
    vec3 velvet = ink + max(vec3(0.),wash)*(.92-.7*UV.y);
    velvet += vec3(.052,.042,.105)*(1.-smoothstep(.0,.85,length(UV-vec2(.03,.07))));
    float edge = smoothstep(0.,.135,min(uv.x,1.-uv.x));
    float mask = edge * smoothstep(58.,157.,p.y)*(1.-smoothstep(286.,503.,p.y));
    mask *= 1.-smoothstep(.355,.55,length((uv-.5)*vec2(.97,1.05)));
    float level = frosted ? 4.6 : (detail < .5 ? 3.8 : 0.);
    vec3 color = mix(velvet,jacket(uv,level),detail*mask*.99);
    if (frosted) {
        // Keep pale jackets from washing out the small speed labels.
        float light = dot(color,vec3(.2126,.7152,.0722));
        color *= 1. - .43*smoothstep(.15,.48,light);
    }
    float grain = fract(52.982 * fract(dot(p,vec2(.06711056,.00583715))))-.5;
    color = mix(color,ink,darkness) + grain*.012;
    COLOR=vec4(color,1.);
}
