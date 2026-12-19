package youtube

import (
	"net/url"
	"regexp"
	"strings"
)

var (
	idPattern    = regexp.MustCompile(`^[A-Za-z0-9_-]{11}$`)
	videoHosts   = map[string]bool{"youtube.com": true, "m.youtube.com": true, "music.youtube.com": true}
	pathPrefixes = []string{"/shorts/", "/live/", "/embed/"}
)

func videoID(link *url.URL) string {
	if link.Query().Has("list") {
		return ""
	}
	host := strings.TrimPrefix(strings.ToLower(link.Hostname()), "www.")
	if host == "youtu.be" {
		return valid(strings.Trim(link.Path, "/"))
	}
	if !videoHosts[host] {
		return ""
	}
	if link.Path == "/watch" {
		return valid(link.Query().Get("v"))
	}
	return valid(pathID(link.Path))
}

func pathID(path string) string {
	for _, prefix := range pathPrefixes {
		if id, ok := strings.CutPrefix(path, prefix); ok {
			return strings.Trim(id, "/")
		}
	}
	return ""
}

func valid(id string) string {
	if idPattern.MatchString(id) {
		return id
	}
	return ""
}
