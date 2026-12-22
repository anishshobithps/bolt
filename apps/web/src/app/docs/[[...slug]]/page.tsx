import { findNeighbour } from "fumadocs-core/page-tree"
import type { Metadata } from "next"
import { notFound } from "next/navigation"
import { mdxComponents } from "@/components/docs/mdx-components"
import { Pager } from "@/components/docs/pager"
import { TableOfContents } from "@/components/docs/toc"
import { previewMetadata } from "@/lib/og/metadata"
import { docsPreviewPath } from "@/lib/og/pages"
import { site } from "@/lib/site"
import { source } from "@/lib/source"

type DocsPageProps = { params: Promise<{ slug?: string[] }> }

async function findPage({ params }: DocsPageProps) {
  const { slug } = await params
  return source.getPage(slug) ?? notFound()
}

export const generateStaticParams = () => source.generateParams()

export async function generateMetadata(props: DocsPageProps): Promise<Metadata> {
  const { data, url, slugs } = await findPage(props)
  return previewMetadata({
    title: data.title,
    description: data.description ?? site.description,
    url,
    image: docsPreviewPath(slugs),
  })
}

export default async function DocsPage(props: DocsPageProps) {
  const page = await findPage(props)
  const { body: Content, toc } = await page.data.load()
  const neighbours = findNeighbour(source.getPageTree(), page.url)
  return (
    <div className="xl:grid xl:grid-cols-[minmax(0,1fr)_14rem]">
      <main id="content" className="mx-auto w-full max-w-[58rem] px-5 pt-10 pb-20 sm:px-8 lg:pt-12">
        <h1 className="display text-[clamp(2.5rem,8vw,4rem)]">{page.data.title}</h1>
        <p className="mt-4 text-pretty text-lg text-muted-foreground">{page.data.description}</p>
        <article className="prose mt-10">
          <Content components={mdxComponents} />
        </article>
        <Pager {...neighbours} />
        <a
          href={`${site.docsSource}/${page.path}`}
          className="mt-6 inline-flex min-h-11 items-center text-muted-foreground text-sm underline underline-offset-4 fine:hover:text-foreground"
        >
          Edit this page on GitHub
        </a>
      </main>
      <aside className="sticky top-18 hidden max-h-[calc(100dvh-4.5rem)] self-start overflow-y-auto pt-14 pb-10 xl:block">
        <TableOfContents toc={toc} />
      </aside>
    </div>
  )
}
