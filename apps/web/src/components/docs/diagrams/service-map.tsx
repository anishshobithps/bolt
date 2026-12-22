import { Diagram, Label, Line, Outside, Service } from "./parts"

export function ServiceMap() {
  return (
    <Diagram label="How the services connect" width={960} height={600}>
      <rect x="226" y="24" width="514" height="376" rx="24" className="diagram-group" />
      <Label x={250} y={56} anchor="start">
        Bolt
      </Label>

      <Line d="M184 120H246" both />
      <Label x={106} y={182}>
        WebSocket
      </Label>
      <Line d="M184 320H246" both />
      <Label x={106} y={382}>
        encrypted with DAVE
      </Label>

      <Line d="M334 168V272" />
      <Label x={322} y={225} anchor="end">
        control
      </Label>
      <Line d="M392 272V168" />
      <Label x={404} y={225} anchor="start">
        events
      </Label>
      <Line d="M480 120H590Q606 120 606 136V272" />
      <Label x={618} y={205} anchor="start">
        lookups
      </Label>

      <Line d="M480 104H774" plain />
      <Line d="M722 320H774" plain />
      <Line d="M363 368V504" />
      <Label x={375} y={452} anchor="start">
        downloads audio
      </Label>
      <Line d="M606 368V504" />
      <Label x={618} y={452} anchor="start">
        searches
      </Label>

      <Outside x={100} y={120} title="Discord" note="commands" />
      <Outside x={100} y={320} title="Discord" note="voice" />
      <Service x={363} y={120} title="Gateway" note="commands, queues" logo="elixir" metal="nylon" />
      <Service x={363} y={320} title="Engine" note="voice, filters" logo="rust" metal="brass" />
      <Service x={606} y={320} title="Resolver" note="search, streams" logo="go" metal="zinc" />
      <Outside x={860} y={104} title="Postgres" note="settings, queues" />
      <Outside x={860} y={320} title="Redis" note="shared cache" />
      <Outside x={363} y={542} width={200} title="Media servers" note="where the audio is" />
      <Outside x={606} y={542} width={200} title="YouTube" note="and other sites" />
    </Diagram>
  )
}
