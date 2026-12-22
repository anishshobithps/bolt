"use client"

import { Button } from "@ui-sdk/react/button"
import { clock, request } from "@/lib/player"
import { songs } from "@/lib/songs"

export function SongRequest() {
  return (
    <div className="rounded-2xl border bg-card">
      <p className="flex items-center gap-2.5 border-b px-5 py-4 font-mono text-lg">
        <span className="rounded-md bg-primary px-2 py-0.5 text-primary-foreground">/play</span>
        <span className="text-muted-foreground">song name</span>
      </p>
      <ul className="p-2">
        {songs.map((song) => (
          <li key={song.id}>
            <Button
              onClick={() => request(song.id)}
              className="flex min-h-14 w-full items-center gap-3 rounded-xl px-3 text-start transition-[background-color,scale] duration-150 ease-out active:scale-[0.98] fine:hover:bg-muted"
            >
              <span className="grow">
                <span className="block font-semibold">{song.title}</span>
                <span className="block text-muted-foreground text-sm">{song.artist}</span>
              </span>
              <span className="font-mono text-muted-foreground text-sm">{clock(song.seconds)}</span>
            </Button>
          </li>
        ))}
      </ul>
    </div>
  )
}
