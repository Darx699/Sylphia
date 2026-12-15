shader_type spatial;
render_mode unshaded, depth_draw_always, cull_disabled, shadows_disabled, fog_disabled;

// One solid colour per instance. The shallow bevel is the OBJ's own geometry.
void fragment() {
    float face = abs(NORMAL.z);
    ALPHA = COLOR.a;
    ALBEDO = COLOR.rgb * mix(0.52,1.0,face);
}
