"use client"

import {
  PauseIcon,
  PlayIcon,
  RepeatIcon,
  RepeatOnceIcon,
  SkipBackIcon,
  SkipForwardIcon,
  SpeakerHighIcon,
  SpeakerLowIcon,
} from "@phosphor-icons/react"
import { Button } from "@ui-sdk/react/button"
import type { ComponentProps } from "react"
import { Mark } from "@/components/brand/mark"
import { cn } from "@/lib/cn"
import { presets } from "@/lib/equalizer"
import { clock, controls, type Loop, type Player, upcoming, usePlayer } from "@/lib/player"
import { songById } from "@/lib/songs"

const loopLabels: Record<Loop, string> = { off: "Off", track: "Song", queue: "Queue" }

function Record({ title }: { title: string }) {
  return (
    <div
      className="grid aspect-square w-24 shrink-0 place-items-center rounded-xl bg-muted sm:w-32"
      title={title}
    >
      <Mark className="record size-3/5 text-bolt" />
    </div>
  )
}

function Progress({ position, seconds }: { position: number; seconds: number }) {
  return (
    <div className="flex items-center gap-3 font-mono text-muted-foreground text-sm">
      <span className="w-10">{clock(position)}</span>
      <span className="relative h-1 grow overflow-hidden rounded-full bg-border">
        <span
          className="absolute inset-0 origin-left bg-bolt rtl:origin-right"
          style={{ transform: `scaleX(${position / seconds})` }}
        />
      </span>
      <span className="w-10 text-end">{clock(seconds)}</span>
    </div>
  )
}

function details(player: Player) {
  const next = upcoming(player)[0]
  return [
    ["Up next", next?.title ?? "Nothing queued"],
    ["Loop", loopLabels[player.loop]],
    ["Volume", `${player.volume}%`],
    ["Sound", player.preset === "flat" ? "Original" : presets[player.preset].label],
  ]
}

function ControlButton({ className, ...props }: ComponentProps<typeof Button> & { className?: string }) {
  return (
    <Button
      className={cn(
        "key key-steel grid h-12 min-w-12 grow place-items-center rounded-xl bg-muted fine:hover:bg-border",
        className,
      )}
      {...props}
    />
  )
}

function Controls({ player }: { player: Player }) {
  const LoopIcon = player.loop === "track" ? RepeatOnceIcon : RepeatIcon
  const ToggleIcon = player.playing ? PauseIcon : PlayIcon
  return (
    <div className="grid grid-cols-3 gap-x-2 gap-y-3 pb-1 sm:grid-cols-6">
      <ControlButton aria-label="Back" onClick={controls.back}>
        <SkipBackIcon weight="fill" className="size-5 rtl:-scale-x-100" />
      </ControlButton>
      <ControlButton
        aria-label={player.playing ? "Pause" : "Play"}
        onClick={controls.toggle}
        className="key-primary bg-primary text-primary-foreground fine:hover:bg-chalk"
      >
        <ToggleIcon weight="fill" className="size-5" />
      </ControlButton>
      <ControlButton aria-label="Skip" onClick={controls.skip}>
        <SkipForwardIcon weight="fill" className="size-5 rtl:-scale-x-100" />
      </ControlButton>
      <ControlButton
        aria-label={`Loop: ${loopLabels[player.loop]}`}
        onClick={controls.loop}
        className={player.loop === "off" ? undefined : "text-bolt"}
      >
        <LoopIcon weight="bold" className="size-5" />
      </ControlButton>
      <ControlButton aria-label="Volume down" onClick={controls.quieter}>
        <SpeakerLowIcon weight="fill" className="size-5 rtl:-scale-x-100" />
      </ControlButton>
      <ControlButton aria-label="Volume up" onClick={controls.louder}>
        <SpeakerHighIcon weight="fill" className="size-5 rtl:-scale-x-100" />
      </ControlButton>
    </div>
  )
}

export function PlayerCard() {
  const player = usePlayer()
  const song = songById(player.queue[player.index])
  return (
    <div
      data-loop=""
      data-playing={player.playing ? "" : undefined}
      className="rounded-2xl border bg-card p-4 sm:p-6"
    >
      <div className="flex items-center gap-4 sm:gap-6">
        <Record title={song.title} />
        <div className="min-w-0" aria-live="polite">
          <p className="text-muted-foreground text-sm">{player.playing ? "Now playing" : "Paused"}</p>
          <p className="text-balance font-bold text-2xl leading-tight sm:text-3xl">{song.title}</p>
          <p className="mt-1 text-muted-foreground">by {song.artist}</p>
        </div>
      </div>
      <div className="mt-6">
        <Progress position={player.position} seconds={song.seconds} />
      </div>
      <dl className="my-6 grid grid-cols-2 gap-x-4 gap-y-4 sm:grid-cols-4">
        {details(player).map(([name, value]) => (
          <div key={name} className="min-w-0">
            <dt className="text-muted-foreground text-sm">{name}</dt>
            <dd className="truncate font-semibold">{value}</dd>
          </div>
        ))}
      </dl>
      <Controls player={player} />
    </div>
  )
}
