// Never run. The binary starts in Foundation's NSExtensionMain: Package.swift tells the linker so.
// Calling it from here, as the preview does, works only for an extension with a view. Without one,
// NSExtensionMain calls the binary's entry point again, which would be this file, without end.
