package main

import (
	"embed"
	"io/fs"
	"log"

	"github.com/wailsapp/wails/v3/pkg/application"
	"github.com/wailsapp/wails/v3/pkg/events"
)

//go:embed frontend
var assets embed.FS

//go:embed appicon.png
var appIcon []byte

func main() {
	svc := NewPickCopyService()

	sub, err := fs.Sub(assets, "frontend")
	if err != nil {
		log.Fatal(err)
	}

	app := application.New(application.Options{
		Name:        "PickCopy",
		Description: "Copies the original photos your client picked.",
		Icon:        appIcon,
		Services:    []application.Service{application.NewService(svc)},
		Assets: application.AssetOptions{
			Handler: application.AssetFileServerFS(sub),
		},
	})

	win := app.Window.NewWithOptions(application.WebviewWindowOptions{

		Title:            "PickCopy",
		Width:            1000,
		Height:           700,
		MinWidth:         900,
		MinHeight:        600,
		BackgroundColour: application.NewRGB(245, 248, 252),
		URL:              "/",
		EnableFileDrop:   true, // UNVERIFIED: option name for native file drop
	})

	// Window X: ask first only if a copy is running, otherwise save the log and close.
	// UNVERIFIED: RegisterHook + e.Cancel() on WindowClosing.
	win.RegisterHook(events.Common.WindowClosing, svc.onWindowClosing)

	// Dropped folders / lists. The service enforces "never fill Copy To".
	// UNVERIFIED: WindowFilesDropped, DroppedFiles(), DropTargetDetails() (ok-style return) and ElementID.
	win.OnWindowEvent(events.Common.WindowFilesDropped, func(e *application.WindowEvent) {
		files := e.Context().DroppedFiles()
		id := ""
		if d := e.Context().DropTargetDetails(); d != nil {
			id = d.ElementID
		}
		svc.handleDropEvent(files, id)
	})

	if err := app.Run(); err != nil {
		log.Fatal(err)
	}
}
