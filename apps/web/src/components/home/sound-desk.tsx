"use client"

import { Button } from "@ui-sdk/react/button"
import {
  SegmentedControl,
  SegmentedControlIndicator,
  SegmentedControlItem,
} from "@ui-sdk/react/segmented-control"
import { Slider, SliderControl, SliderIndicator, SliderThumb, SliderTrack } from "@ui-sdk/react/slider"
import { Mark } from "@/components/brand/mark"
import { TabThread } from "@/components/brand/selected"
import { cn } from "@/lib/cn"
import { type Preset, presetNames, presets } from "@/lib/equalizer"
import { controls, isTouched, setPreset, setVolume, usePlayer } from "@/lib/player"
import { Curve } from "./curve"
import { Dial } from "./dial"

const stages = ["Unpack", "Adjust", "Repack"]

function SignalPath({ touched }: { touched: boolean }) {
  return (
    <div
      aria-hidden="true"
      data-loop=""
      className="groove relative h-14 overflow-hidden rounded-xl bg-background"
    >
      <div className="feed absolute inset-y-0 -start-6 flex w-[calc(100%+3rem)] items-center gap-4">
        {Array.from({ length: 60 }, (_, index) => (
          <span key={`packet-${index * 1}`} className="size-2 shrink-0 rounded-[2px] bg-current" />
        ))}
      </div>
      <ol
        className={cn(
          "absolute inset-0 flex items-center justify-center gap-2 px-3 font-mono text-sm transition-[opacity,scale] duration-300 ease-out sm:gap-4",
          touched ? "opacity-100" : "scale-95 opacity-0",
        )}
      >
        {stages.map((stage) => (
          <li key={stage} className="rounded-lg bg-current px-3 py-1.5">
            <span className="text-primary-foreground">{stage}</span>
          </li>
        ))}
      </ol>
    </div>
  )
}

const TURN_PER_STEP = 3.6

function VolumeSlider({ volume }: { volume: number }) {
  return (
    <Slider value={volume} onValueChange={setVolume} min={0} max={200} step={1}>
      <SliderControl className="flex h-11 touch-none items-center">
        <SliderTrack className="relative h-2.5 w-full rounded-full">
          <span aria-hidden="true" className="threaded absolute inset-0 rounded-full text-border" />
          <SliderIndicator className="threaded h-full rounded-full" />
          <SliderThumb
            aria-label="Volume"
            className="grid size-10 place-items-center rounded-full bg-card has-[:focus-visible]:outline-3 has-[:focus-visible]:outline-ring"
          >
            <Mark className="size-8" style={{ rotate: `${(volume - 100) * TURN_PER_STEP}deg` }} />
          </SliderThumb>
        </SliderTrack>
      </SliderControl>
    </Slider>
  )
}

function PresetPicker({ preset }: { preset: Preset }) {
  return (
    <SegmentedControl
      aria-label="Equalizer preset"
      value={preset}
      onValueChange={(value) => setPreset(value as Preset)}
      className="relative isolate groove grid grid-cols-3 rounded-xl bg-background p-1"
    >
      <SegmentedControlIndicator className="absolute top-(--segmented-control-indicator-top) left-(--segmented-control-indicator-left) -z-10 h-(--segmented-control-indicator-height) w-(--segmented-control-indicator-width) rounded-lg bg-muted transition-[top,left,width,height] duration-200 ease-out not-data-visible:hidden data-[activation-direction=none]:transition-none motion-reduce:transition-none">
        <TabThread />
      </SegmentedControlIndicator>
      {presetNames.map((name) => (
        <SegmentedControlItem
          key={name}
          value={name}
          className="min-h-12 whitespace-nowrap rounded-lg px-1 pb-1 font-bold text-muted-foreground text-sm sm:text-base transition-colors duration-150 data-checked:text-foreground fine:hover:text-foreground"
        >
          {presets[name].label}
        </SegmentedControlItem>
      ))}
    </SegmentedControl>
  )
}

const status = (touched: boolean) =>
  touched ? "Bolt is now adjusting the sound as it plays" : "The music goes straight through, unchanged"

export function SoundDesk() {
  const player = usePlayer()
  const touched = isTouched(player)
  const tint = cn("transition-colors duration-300", touched ? "text-bolt" : "text-nylon")
  return (
    <div className="grid items-center gap-10 lg:grid-cols-2 lg:gap-16">
      <Dial volume={player.volume} touched={touched} />
      <div className="grid gap-7 rounded-2xl border bg-card p-5 sm:p-8">
        <div className={tint}>
          <div className="flex items-baseline justify-between text-foreground">
            <span className="font-semibold">Volume</span>
            <span className="font-mono text-2xl">{player.volume}%</span>
          </div>
          <VolumeSlider volume={player.volume} />
        </div>
        <div className={tint}>
          <Curve preset={player.preset} />
        </div>
        <PresetPicker preset={player.preset} />
        <div>
          <div className={tint}>
            <SignalPath touched={touched} />
          </div>
          <p aria-live="polite" className="mt-4 min-h-[3lh] text-muted-foreground sm:min-h-[2lh]">
            {status(touched)}
          </p>
          <div className="flex flex-wrap gap-3 max-sm:*:flex-1">
            <Button
              onClick={controls.toggle}
              className="key min-h-13 rounded-xl bg-primary whitespace-nowrap px-3 font-bold sm:px-6 text-lg text-primary-foreground fine:hover:bg-chalk"
            >
              {player.playing ? "Pause the song" : "Play something"}
            </Button>
            {touched && (
              <Button
                onClick={() => {
                  setVolume(100)
                  setPreset("flat")
                }}
                className="key key-steel min-h-13 rounded-xl border bg-muted whitespace-nowrap px-3 font-bold sm:px-6 text-lg fine:hover:border-muted-foreground"
              >
                Put it back
              </Button>
            )}
          </div>
        </div>
      </div>
    </div>
  )
}
