const byId = (id) => document.getElementById(id);
const search = byId("query");
const podcastSelect = byId("podcast");
const order = byId("order");
const feedUrl = byId("feed-url");
const importButton = byId("import-form").querySelector("button");
const related = byId("related");
const audio = byId("audio");
const publicationDate = new Intl.DateTimeFormat("de-AT", { timeZone: "UTC", dateStyle: "medium" });
const initial = new URLSearchParams(location.search);
let selected = initial.get("podcast");
let data;
let lastSnapshot;
let refreshVersion = 0;
let searchTimer;
let pollTimer;

search.value = initial.get("q") ?? "";

function element(tag, content, className) {
  const result = document.createElement(tag);
  if (content !== undefined) result.textContent = content;
  if (className) result.className = className;
  return result;
}

function button(label, onClick) {
  const result = element("button", label);
  result.type = "button";
  result.addEventListener("click", onClick);
  return result;
}

function safeUrl(value) {
  if (!value) return null;
  try {
    const url = new URL(value);
    if (url.protocol === "https:" || url.protocol === "http:") return url.href;
  } catch {
    return null;
  }
  return null;
}

async function api(path, body) {
  const response = await fetch(path, body ? {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  } : undefined);
  const payload = await response.json();
  if (!response.ok) throw new Error(payload.error ?? "Anfrage fehlgeschlagen.");
  return payload;
}

function updateAddress() {
  const url = new URL(location.href);
  if (selected) url.searchParams.set("podcast", selected);
  if (search.value.trim()) url.searchParams.set("q", search.value.trim());
  else url.searchParams.delete("q");
  history.replaceState(null, "", url);
}

async function refresh() {
  clearTimeout(pollTimer);
  const version = ++refreshVersion;
  try {
    const params = new URLSearchParams({ podcast: selected ?? "", q: search.value.trim() });
    const next = await api("/api/library?" + params);
    if (version !== refreshVersion) return;
    data = next;
    selected = next.selectedId;
    updateAddress();
    const snapshot = JSON.stringify(next);
    if (snapshot !== lastSnapshot) {
      lastSnapshot = snapshot;
      render();
    }
    if (next.progress.queued || next.progress.working) pollTimer = setTimeout(refresh, 1400);
  } catch (error) {
    if (version === refreshVersion) {
      const status = data?.selectedId ? byId("library-error") : byId("import-status");
      status.textContent = error.message;
    }
  }
}

function fillOptions(select, options, value) {
  select.replaceChildren(...options.map(({ id, title }) => new Option(title, id)));
  if (options.some((item) => item.id === value)) select.value = value;
}

function renderRelations() {
  const available = data.podcasts.filter((item) => item.id !== selected && !data.relatedIds.includes(item.id));
  byId("relations").hidden = data.podcasts.length < 2;
  byId("relation-form").hidden = !available.length;
  byId("relation-title").textContent = data.relatedIds.length
    ? "Podcasts verknüpfen · " + data.relatedIds.length + " aktiv"
    : "Podcasts verknüpfen";
  const chosen = related.value;
  fillOptions(related, [{ id: "", title: "Podcast auswählen" }, ...available], chosen);
  byId("related-list").replaceChildren(...data.podcasts.filter((item) => data.relatedIds.includes(item.id)).map((item) => {
    const li = element("li");
    const unlink = button("Verknüpfung lösen", async () => {
      await linkPodcast(item.id, false);
      byId("relation-title").focus();
    });
    unlink.setAttribute("aria-label", "Verknüpfung mit " + item.title + " lösen");
    li.append(element("span", item.title), unlink);
    return li;
  }));
}

async function linkPodcast(id, linked) {
  try {
    await api("/api/relations", { podcast: selected, related: id, linked });
    await refresh();
  } catch (error) {
    byId("library-error").textContent = error.message;
  }
}

function renderFacets() {
  const facetRows = [];
  for (const [key, title] of [["people", "Personen"], ["topics", "Themen"]]) {
    const counts = new Map();
    for (const episode of data.episodes) {
      for (const term of episode[key]) counts.set(term, (counts.get(term) ?? 0) + 1);
    }
    const terms = [...counts].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0], "de")).slice(0, 8);
    if (!terms.length) continue;
    const row = element("div", undefined, "facets");
    row.append(element("strong", title));
    for (const [term] of terms) {
      row.append(button(term, () => {
        search.value = term;
        search.focus();
        void refresh();
      }));
    }
    facetRows.push(row);
  }
  byId("facets").replaceChildren(...facetRows);
}

function formatTimestamp(seconds) {
  const minutes = Math.floor(seconds / 60);
  return minutes + ":" + String(Math.floor(seconds % 60)).padStart(2, "0");
}

function playFrom(episode, seconds) {
  const url = safeUrl(episode.audioUrl);
  if (!url) return;
  byId("player").hidden = false;
  byId("player-title").textContent = episode.title;
  byId("player-error").textContent = "";
  if (audio.src !== url) audio.src = url;
  audio.currentTime = seconds;
  void audio.play().catch((error) => {
    if (error.name !== "AbortError") byId("player-error").textContent = "Wiedergabe fehlgeschlagen. Öffne bei Bedarf die Originalfolge.";
  });
  byId("player").scrollIntoView({ block: "nearest" });
}

function renderEpisode({ episode, label, period }, titles) {
  const row = element("li", undefined, "episode");
  const article = element("article");
  const heading = element("h3");
  const url = safeUrl(episode.episodeUrl ?? episode.audioUrl);
  if (url) {
    const link = element("a", episode.title);
    link.href = url;
    link.target = "_blank";
    link.rel = "noopener noreferrer";
    heading.append(link);
  } else heading.textContent = episode.title;
  const source = titles.get(episode.podcastId);
  const status = {
    queued: "Wartet auf Verarbeitung",
    working: "Wird verarbeitet",
    failed: "Verarbeitung fehlgeschlagen",
    ready: episode.transcriptSource === "generated" ? "Automatisch transkribiert" : "Transkript aus dem Feed",
  }[episode.status];
  article.append(heading, element("p", [source, episode.podcastId !== selected ? "Verknüpfter Podcast" : "", status].filter(Boolean).join(" · "), "muted"));
  if (episode.error) {
    article.append(element("p", episode.error, "muted"), button("Erneut verarbeiten", async () => {
      try {
        await api("/api/retry", { id: episode.id });
        await refresh();
      } catch (error) {
        byId("library-error").textContent = error.message;
      }
    }));
  }
  if (period && !episode.hits.length) {
    article.append(element("p", period.excerpt, "muted"));
    if (period.start !== null && safeUrl(episode.audioUrl)) {
      article.append(button(formatTimestamp(period.start) + " anhören", () => playFrom(episode, period.start)));
    }
  }
  if (episode.hits.length) {
    const hits = element("ul", undefined, "hits");
    for (const hit of episode.hits) {
      const item = element("li");
      item.append(element("p", hit.text, "muted"));
      if (hit.start !== null && safeUrl(episode.audioUrl)) {
        item.append(button(formatTimestamp(hit.start) + " anhören", () => playFrom(episode, hit.start)));
      }
      hits.append(item);
    }
    article.append(hits);
  }
  row.append(element("span", label, "episode-time"), article);
  return row;
}

function buildTimeline() {
  const titles = new Map(data.podcasts.map(({ id, title }) => [id, title]));
  const byPublication = order.value === "publication";
  const rows = data.episodes.flatMap((episode) => {
    if (byPublication) {
      const date = episode.publishedAt ? new Date(episode.publishedAt) : null;
      const validDate = date && Number.isFinite(+date);
      return [{ episode, label: validDate ? publicationDate.format(date) : "Datum unbekannt", sort: validDate ? -date.valueOf() : Infinity }];
    }
    const usedYears = new Set();
    const periods = episode.periods.filter((period) => {
      const key = period.yearStart === undefined ? period.label : period.yearStart + ":" + period.yearEnd;
      if (usedYears.has(key)) return false;
      usedYears.add(key);
      return true;
    });
    return periods.length
      ? periods.map((period) => ({ episode, label: period.label, sort: period.yearStart ?? Infinity, period }))
      : [{ episode, label: "Zeit nicht erkannt", sort: Infinity }];
  }).sort((a, b) => a.sort - b.sort);
  const list = byId("episodes");
  list.replaceChildren(...rows.map((row) => renderEpisode(row, titles)));
  list.hidden = !rows.length;
}

function render() {
  const active = data.podcasts.find((item) => item.id === selected);
  byId("library").hidden = !active;
  byId("empty").hidden = !!active;
  if (!active) return;
  byId("podcast-title").textContent = active.title;
  fillOptions(podcastSelect, data.podcasts, selected);
  renderRelations();
  renderFacets();
  const { ready, queued, working, failed } = data.progress;
  const progress = [ready + " verarbeitet", queued ? queued + " warten" : "", working ? working + " in Arbeit" : "", failed ? failed + " fehlgeschlagen" : ""];
  if (search.value.trim()) progress.unshift(data.episodes.length + " Treffer");
  byId("progress").textContent = progress.filter(Boolean).join(" · ");
  byId("library-error").textContent = !data.episodes.length && search.value.trim() ? "Keine Folgen zu diesem Suchbegriff." : "";
  buildTimeline();
}

function showUrlError(show) {
  byId("url-error").hidden = !show;
  feedUrl.setAttribute("aria-invalid", String(show));
  if (show) feedUrl.setAttribute("aria-describedby", "url-error");
  else feedUrl.removeAttribute("aria-describedby");
}

showUrlError(false);
feedUrl.addEventListener("invalid", () => showUrlError(true));
feedUrl.addEventListener("blur", () => showUrlError(feedUrl.matches(":user-invalid")));
feedUrl.addEventListener("input", () => {
  if (feedUrl.validity.valid) showUrlError(false);
});
byId("import-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const status = byId("import-status");
  importButton.disabled = true;
  status.textContent = "Feed wird eingelesen …";
  try {
    const { id } = await api("/api/import", { url: feedUrl.value.trim() });
    selected = id;
    search.value = "";
    status.textContent = "Podcast eingelesen. Die Folgen werden im Hintergrund verarbeitet.";
    await refresh();
  } catch (error) {
    status.textContent = error.message;
  } finally {
    importButton.disabled = false;
  }
});
byId("relation-form").addEventListener("submit", (event) => {
  event.preventDefault();
  void linkPodcast(related.value, true);
});
podcastSelect.addEventListener("change", () => {
  selected = podcastSelect.value;
  audio.pause();
  audio.removeAttribute("src");
  audio.load();
  byId("player").hidden = true;
  void refresh();
});
order.addEventListener("change", buildTimeline);
search.addEventListener("input", () => {
  clearTimeout(searchTimer);
  searchTimer = setTimeout(refresh, 180);
});

void refresh();
