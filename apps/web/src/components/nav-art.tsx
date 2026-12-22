import { Mark } from "@/components/brand/mark"

export function NavArt() {
  return (
    <div aria-hidden="true" className="nav-art">
      <div className="nav-rod" />
      <div className="nav-nut">
        <Mark className="nav-nut-turn size-7 text-bolt" />
      </div>
    </div>
  )
}
