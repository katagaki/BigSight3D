// Channel hotel, seen from Ariake West Pier Park.
// The operator's 2024 profile, PDF page 11, shows the glazed upper
// connection, dark underside and diagonal curtain walls facing the void.
extension World {
    func addChannelSkybridge() {
        guard cityExteriors.filter({ $0.kind == "channelTower" }).count == 2 else { return }
        // Match the underside of the PLATEAU installation on de5fab78.
        // The lower level is estimated from the photograph. Extend the
        // ends into the angled jambs so they meet both tower envelopes.
        box(-605.02, -587.42, 80.0, 96.58, -300.85, -273.09, .channelTower, solid:false)
    }
}

extension SceneBuilder {
    static func channelFacadeShader() -> String {
        """
        #pragma body
        float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
        float3 n = normalize((scn_frame.inverseViewTransform * float4(_surface.normal,0.0)).xyz);
        // Both towers have clipped corners. Their broad, 45 degree front
        // walls face the park, so an X-only normal test misses the glazing.
        float across = abs(p.z+286.94);
        float2 local = p.xz-float2(-596.3,p.z < -286.94 ? -314.6 : -259.0);
        float along = dot(local,float2(n.z,-n.x));
        float inner = 1.0-smoothstep(22.0,24.0,across);
        float span = (1.0-step(14.0,across))*step(79.99,p.y);
        float crownHeight = p.z < -286.94 ? 83.37 : 86.30;
        float crown = step(crownHeight,p.y)*(1.0-inner);
        float podium = 1.0-step(19.95,p.y);
        float2 cell = float2(along/3.32,(p.y-2.5)/4.02);
        // Distinct tall openings between the stone piers on the upper cap.
        cell.y = mix(cell.y,(p.y-crownHeight-1.1)/7.35,crown);
        float2 uv = abs(fract(cell)-0.5);
        float2 aa = clamp(fwidth(cell)*0.43,float2(0.003),float2(0.32));
        float2 opening = mix(float2(0.286,0.301),float2(0.328,0.376),crown);
        float2 inset = 1.0-smoothstep(opening-aa,opening+aa,uv);
        float cap = smoothstep(crownHeight+14.1,crownHeight+15.5,p.y)*crown;
        float pane = inset.x*inset.y*(1.0-cap);
        float3 limestone = float3(0.69,0.514,0.382)*(1.0-0.17*podium);
        float3 recess = float3(0.034,0.054,0.081);
        float3 masonry = mix(limestone,recess,pane);
        masonry *= 1.0-0.16*(1.0-inset.x)*inset.y;
        // Inward walls and link form one dark blue curtain wall.
        float2 grid = float2(mix(along,p.z+286.94,span)/1.59,(p.y-80.0)/4.145);
        float2 edge = 0.5-abs(fract(grid)-0.5);
        float2 blur = clamp(fwidth(grid),float2(0.002),float2(0.5));
        float2 mullion = (1.0-smoothstep(float2(0.0),blur+0.034,edge))*min(float2(1.0),0.045/blur);
        float3 curtain = mix(float3(0.009,0.036,0.072),float3(0.037,0.119,0.205),smoothstep(11.0,101.0,p.y));
        curtain *= 1.0-0.54*max(mullion.x,mullion.y);
        float glazed = max(span,inner*(1.0-0.82*podium));
        float3 finish = mix(masonry,curtain,glazed);
        if (span>0.5 && p.y<81.4) finish = float3(0.008,0.013,0.023);
        _surface.diffuse.rgb = finish;
        _surface.roughness = mix(0.55,0.24,glazed);
        _surface.metalness = 0.09+0.27*glazed;
        _surface.emission.rgb += finish*(0.21+0.17*glazed);
        """
    }
}
