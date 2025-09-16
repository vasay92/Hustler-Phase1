// PortfolioGalleryView.swift
// Enhanced Portfolio Gallery with proper navigation and image viewer
// Path: ClaudeHustlerFirebase/Views/Profile/PortfolioGalleryView.swift

import SwiftUI
import FirebaseFirestore
import FirebaseStorage

// MARK: - Main Portfolio Gallery View
struct PortfolioGalleryView: View {
    let card: PortfolioCard
    let isOwner: Bool
    
    @Environment(\.dismiss) var dismiss
    @StateObject private var firebase = FirebaseService.shared
    
    // State Management
    @State private var selectedImageIndex: Int = 0
    @State private var selectedImageURL: IdentifiableString?
    @State private var showingDeleteConfirmation = false
    @State private var showingEditForm = false
    @State private var imageToDelete: String?
    @State private var isDeleting = false
    @State private var deletionError: String?
    @State private var showingError = false
    @State private var dragOffset: CGSize = .zero
    @State private var currentScale: CGFloat = 1.0
    @State private var showingShareSheet = false
    
    // Computed Properties
    private var allImages: [String] {
        var images: [String] = []
        if let cover = card.coverImageURL {
            images.append(cover)
        }
        images.append(contentsOf: card.mediaURLs)
        return images
    }
    
    private var imageCount: Int {
        allImages.count
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                if !allImages.isEmpty {
                    TabView(selection: $selectedImageIndex) {
                        ForEach(Array(allImages.enumerated()), id: \.offset) { index, imageURL in
                            ImageViewerPage(
                                imageURL: imageURL,
                                onDoubleTap: { handleDoubleTap() },
                                scale: $currentScale,
                                offset: $dragOffset
                            )
                            .tag(index)
                        }
                    }
                    .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                    .ignoresSafeArea()
                    
                    // Overlay Controls
                    VStack {
                        // Top Bar
                        topBarOverlay
                        
                        Spacer()
                        
                        // Bottom Controls
                        bottomControlsOverlay
                    }
                } else {
                    emptyStateView
                }
            }
            .navigationBarHidden(true)
            .statusBar(hidden: true)
            .alert("Delete Image", isPresented: $showingDeleteConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    Task { await deleteSelectedImage() }
                }
            } message: {
                Text("Are you sure you want to delete this image? This action cannot be undone.")
            }
            .alert("Error", isPresented: $showingError) {
                Button("OK") { }
            } message: {
                Text(deletionError ?? "An error occurred")
            }
            .sheet(isPresented: $showingEditForm) {
                EditPortfolioView(card: card)
            }
            .sheet(isPresented: $showingShareSheet) {
                if let imageURL = allImages[safe: selectedImageIndex],
                   let url = URL(string: imageURL) {
                    UnifiedShareSheet(items: [url])
                }
            }
        }
    }
    
    // MARK: - Subviews
    
    @ViewBuilder
    private var topBarOverlay: some View {
        HStack {
            Button(action: { dismiss() }) {
                Image(systemName: "xmark")
                    .font(.title2)
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.black.opacity(0.5))
                    .clipShape(Circle())
            }
            
            Spacer()
            
            VStack(alignment: .trailing) {
                Text(card.title)
                    .font(.headline)
                    .foregroundColor(.white)
                
                if imageCount > 1 {
                    Text("\(selectedImageIndex + 1) of \(imageCount)")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.8))
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.5))
            .cornerRadius(10)
            
            Spacer()
            
            if isOwner {
                Menu {
                    Button(action: { showingEditForm = true }) {
                        Label("Edit Portfolio", systemImage: "pencil")
                    }
                    
                    Button(action: {
                        imageToDelete = allImages[safe: selectedImageIndex]
                        showingDeleteConfirmation = true
                    }) {
                        Label("Delete Image", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.title2)
                        .foregroundColor(.white)
                        .padding()
                        .background(Color.black.opacity(0.5))
                        .clipShape(Circle())
                }
            }
        }
        .padding()
    }
    
    @ViewBuilder
    private var bottomControlsOverlay: some View {
        VStack(spacing: 12) {
            // Image Indicators
            if imageCount > 1 {
                HStack(spacing: 8) {
                    ForEach(0..<imageCount, id: \.self) { index in
                        Circle()
                            .fill(selectedImageIndex == index ? Color.white : Color.white.opacity(0.5))
                            .frame(width: 8, height: 8)
                            .scaleEffect(selectedImageIndex == index ? 1.2 : 1.0)
                            .animation(.easeInOut(duration: 0.2), value: selectedImageIndex)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.5))
                .cornerRadius(20)
            }
            
            // Action Buttons
            HStack(spacing: 30) {
                Button(action: { showingShareSheet = true }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title2)
                        .foregroundColor(.white)
                }
                
                if card.description != nil && !card.description!.isEmpty {
                    Button(action: { /* Show description */ }) {
                        Image(systemName: "info.circle")
                            .font(.title2)
                            .foregroundColor(.white)
                    }
                }
            }
            .padding()
            .background(Color.black.opacity(0.5))
            .cornerRadius(25)
        }
        .padding(.bottom, 30)
    }
    
    @ViewBuilder
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 60))
                .foregroundColor(.gray)
            
            Text("No Images")
                .font(.title2)
                .foregroundColor(.white)
            
            if isOwner {
                Button(action: { showingEditForm = true }) {
                    Text("Add Images")
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.blue)
                        .cornerRadius(20)
                }
            }
            
            Button(action: { dismiss() }) {
                Text("Close")
                    .foregroundColor(.white.opacity(0.7))
            }
        }
    }
    
    // MARK: - Functions
    
    private func handleDoubleTap() {
        withAnimation(.spring()) {
            if currentScale > 1 {
                currentScale = 1
                dragOffset = .zero
            } else {
                currentScale = 2
            }
        }
    }
    
    private func deleteSelectedImage() async {
        guard let imageURL = imageToDelete,
              let cardId = card.id else { return }
        
        isDeleting = true
        
        do {
            // Remove from array
            var updatedMediaURLs = card.mediaURLs.filter { $0 != imageURL }
            var updateData: [String: Any] = ["mediaURLs": updatedMediaURLs]
            
            // If deleting cover image, update that too
            if card.coverImageURL == imageURL {
                updateData["coverImageURL"] = FieldValue.delete()
            }
            
            // Update Firestore
            try await firebase.db.collection("portfolioCards")
                .document(cardId)
                .updateData(updateData)
            
            // Delete from Storage
            if let url = URL(string: imageURL),
               let pathComponents = url.pathComponents.last {
                let storageRef = Storage.storage().reference().child("portfolio/\(firebase.currentUser?.id ?? "")/\(pathComponents)")
                try await storageRef.delete()
            }
            
            // Update local state
            if selectedImageIndex > 0 {
                selectedImageIndex -= 1
            }
            
            isDeleting = false
            
            // Dismiss if no more images
            if updatedMediaURLs.isEmpty && card.coverImageURL == imageURL {
                dismiss()
            }
        } catch {
            deletionError = error.localizedDescription
            showingError = true
            isDeleting = false
        }
    }
}

// MARK: - Image Viewer Page Component
struct ImageViewerPage: View {
    let imageURL: String
    let onDoubleTap: () -> Void
    @Binding var scale: CGFloat
    @Binding var offset: CGSize
    
    @State private var image: UIImage?
    @State private var isLoading = true
    @State private var loadError = false
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let image = image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .scaleEffect(scale)
                        .offset(offset)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { value in
                                    scale = value
                                }
                                .onEnded { _ in
                                    withAnimation {
                                        if scale < 1 {
                                            scale = 1
                                            offset = .zero
                                        } else if scale > 3 {
                                            scale = 3
                                        }
                                    }
                                }
                        )
                        .simultaneousGesture(
                            scale > 1 ? DragGesture()
                                .onChanged { value in
                                    offset = CGSize(
                                        width: value.translation.width,
                                        height: value.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    withAnimation {
                                        // Limit drag bounds
                                        let maxOffset = geometry.size.width * (scale - 1) / 2
                                        offset.width = min(max(offset.width, -maxOffset), maxOffset)
                                        offset.height = min(max(offset.height, -maxOffset), maxOffset)
                                    }
                                } : nil
                        )
                        .onTapGesture(count: 2) {
                            onDoubleTap()
                        }
                } else if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.5)
                } else if loadError {
                    VStack(spacing: 20) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 50))
                            .foregroundColor(.gray)
                        Text("Failed to load image")
                            .foregroundColor(.gray)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            loadImage()
        }
    }
    
    private func loadImage() {
        guard let url = URL(string: imageURL) else {
            loadError = true
            isLoading = false
            return
        }
        
        URLSession.shared.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                if let data = data, let uiImage = UIImage(data: data) {
                    self.image = uiImage
                } else {
                    self.loadError = true
                }
                self.isLoading = false
            }
        }.resume()
    }
}

// Note: Helper structures moved to SharedComponents.swift
// Using UnifiedShareSheet, IdentifiableString, and Array safe subscript from SharedComponents

// MARK: - Edit Portfolio View
struct EditPortfolioView: View {
    let card: PortfolioCard
    @Environment(\.dismiss) var dismiss
    @StateObject private var firebase = FirebaseService.shared
    
    @State private var title: String
    @State private var description: String
    @State private var newImages: [UIImage] = []
    @State private var showingImagePicker = false
    @State private var isUpdating = false
    
    init(card: PortfolioCard) {
        self.card = card
        _title = State(initialValue: card.title)
        _description = State(initialValue: card.description ?? "")
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section("Portfolio Title") {
                    TextField("Title", text: $title)
                }
                
                Section("Description") {
                    TextEditor(text: $description)
                        .frame(minHeight: 100)
                }
                
                Section("Add Images") {
                    Button(action: { showingImagePicker = true }) {
                        HStack {
                            Image(systemName: "photo.on.rectangle.angled")
                            Text("Select Images")
                        }
                    }
                    
                    if !newImages.isEmpty {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(Array(newImages.enumerated()), id: \.offset) { index, image in
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 80, height: 80)
                                        .clipped()
                                        .cornerRadius(8)
                                        .overlay(
                                            Button(action: {
                                                newImages.remove(at: index)
                                            }) {
                                                Image(systemName: "xmark.circle.fill")
                                                    .foregroundColor(.white)
                                                    .background(Color.black.opacity(0.6))
                                                    .clipShape(Circle())
                                            }
                                            .padding(4),
                                            alignment: .topTrailing
                                        )
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Edit Portfolio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        Task { await updatePortfolio() }
                    }
                    .disabled(title.isEmpty || isUpdating)
                }
            }
            .disabled(isUpdating)
            .sheet(isPresented: $showingImagePicker) {
                UnifiedImagePicker(images: $newImages, singleImage: .constant(nil))
            }
        }
    }
    
    private func updatePortfolio() async {
        guard let cardId = card.id else { return }
        isUpdating = true
        
        do {
            var updateData: [String: Any] = [
                "title": title,
                "description": description,
                "updatedAt": Date()
            ]
            
            // Upload new images if any
            if !newImages.isEmpty {
                var newImageURLs: [String] = []
                for (index, image) in newImages.enumerated() {
                    let path = "portfolio/\(firebase.currentUser?.id ?? "")/\(UUID().uuidString)_\(index).jpg"
                    let url = try await firebase.uploadImage(image, path: path)
                    newImageURLs.append(url)
                }
                
                // Append to existing media URLs
                var allMediaURLs = card.mediaURLs
                allMediaURLs.append(contentsOf: newImageURLs)
                updateData["mediaURLs"] = allMediaURLs
            }
            
            try await firebase.db.collection("portfolioCards")
                .document(cardId)
                .updateData(updateData)
            
            dismiss()
        } catch {
            print("Error updating portfolio: \(error)")
            isUpdating = false
        }
    }
}

// Note: ImagePicker moved to SharedComponents.swift as UnifiedImagePicker

import PhotosUI
