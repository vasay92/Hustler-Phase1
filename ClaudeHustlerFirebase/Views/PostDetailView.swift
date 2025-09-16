// PostDetailView.swift
// Updated with unified components - no duplicate declarations
// Path: ClaudeHustlerFirebase/Views/Post/PostDetailView.swift

import SwiftUI
import Firebase
import FirebaseFirestore

struct PostDetailView: View {
    let post: ServicePost
    @StateObject private var firebase = FirebaseService.shared
    @Environment(\.dismiss) var dismiss
    
    @State private var selectedPhotoIndex = 0
    @State private var isSaved = false
    @State private var showingShareSheet = false
    @State private var showingMessageView = false
    @State private var posterInfo: User?
    @State private var showingEditView = false
    @State private var showingDeleteConfirmation = false
    @State private var isDeleting = false
    
    private let yearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy"
        return formatter
    }()
    
    var body: some View {
        NavigationView {
            ZStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // Photo Gallery
                        photoGallerySection
                        
                        // Post Details
                        postDetailsSection
                        
                        // User Info
                        userInfoSection
                        
                        // Action Buttons
                        actionButtonsSection
                        
                        Spacer(minLength: 100)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(action: { dismiss() }) {
                            HStack {
                                Image(systemName: "chevron.left")
                                Text("Back")
                            }
                            .foregroundColor(.primary)
                        }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        HStack {
                            Button(action: { showingShareSheet = true }) {
                                Image(systemName: "square.and.arrow.up")
                                    .foregroundColor(.primary)
                            }
                            
                            // Options menu for post owner
                            if post.userId == firebase.currentUser?.id {
                                Menu {
                                    Button(action: { showingEditView = true }) {
                                        Label("Edit Post", systemImage: "pencil")
                                    }
                                    
                                    Divider()
                                    
                                    Button(role: .destructive, action: { showingDeleteConfirmation = true }) {
                                        Label("Delete Post", systemImage: "trash")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .foregroundColor(.primary)
                                }
                            }
                        }
                    }
                }
                
                // Bottom Action Buttons
                bottomActionButtons
            }
        }
        .navigationBarHidden(true)
        .task {
            await loadPosterInfo()
            await checkSaveStatus()
        }
        .sheet(isPresented: $showingShareSheet) {
            UnifiedShareSheet(items: [post.title, post.description])
        }
        .fullScreenCover(isPresented: $showingMessageView) {
            ChatView(
                recipientId: post.userId,
                contextType: .post,
                contextId: post.id,
                contextData: (
                    title: post.title,
                    image: post.imageURLs.first,
                    userId: post.userId
                ),
                isFromContentView: true
            )
        }
        .fullScreenCover(isPresented: $showingEditView) {
            EditServicePostView(post: post)
        }
        .confirmationDialog("Delete Post?", isPresented: $showingDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                Task {
                    await deletePost()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This action cannot be undone. Your post will be permanently deleted.")
        }
        .overlay(
            Group {
                if isDeleting {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                        .overlay(
                            VStack {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(1.5)
                                Text("Deleting...")
                                    .foregroundColor(.white)
                                    .padding(.top)
                            }
                        )
                }
            }
        )
    }
    
    // MARK: - View Components
    
    @ViewBuilder
    private var photoGallerySection: some View {
        if !post.imageURLs.isEmpty {
            VStack(spacing: 0) {
                TabView(selection: $selectedPhotoIndex) {
                    ForEach(Array(post.imageURLs.enumerated()), id: \.offset) { index, imageURL in
                        AsyncImage(url: URL(string: imageURL)) { image in
                            image
                                .resizable()
                                .scaledToFit()
                        } placeholder: {
                            Rectangle()
                                .fill(Color.gray.opacity(0.2))
                                .overlay(
                                    ProgressView()
                                )
                        }
                        .frame(height: 350)
                        .tag(index)
                    }
                }
                .frame(height: 350)
                .tabViewStyle(PageTabViewStyle())
                
                // Thumbnail Strip
                if post.imageURLs.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(post.imageURLs.enumerated()), id: \.offset) { index, imageURL in
                                AsyncImage(url: URL(string: imageURL)) { image in
                                    image
                                        .resizable()
                                        .scaledToFill()
                                } placeholder: {
                                    Rectangle()
                                        .fill(Color.gray.opacity(0.2))
                                }
                                .frame(width: 60, height: 60)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(selectedPhotoIndex == index ? Color.blue : Color.clear, lineWidth: 3)
                                )
                                .onTapGesture {
                                    selectedPhotoIndex = index
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var postDetailsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Title
            Text(post.title)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(.primary)
            
            // Category & Type Badge
            HStack {
                Label(post.category.displayName, systemImage: categoryIcon(for: post.category))
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(15)
                
                Text(post.isRequest ? "REQUEST" : "OFFER")
                    .font(.caption)
                    .fontWeight(.bold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .foregroundColor(.white)
                    .background(post.isRequest ? Color.orange : Color.green)
                    .cornerRadius(15)
                
                Spacer()
            }
            
            // Price
            if let price = post.price {
                HStack {
                    Text("$")
                        .font(.title3)
                        .foregroundColor(.green)
                    Text("\(Int(price))")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundColor(.green)
                }
            }
            
            // Description
            Text(post.description)
                .font(.body)
                .foregroundColor(.primary)
                .padding(.top, 8)
            
            // Location
            if let location = post.location {
                Label(location, systemImage: "location")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .padding(.top, 4)
            }
            
            // Posted Date
            Label(formatDate(post.createdAt), systemImage: "calendar")
                .font(.caption)
                .foregroundColor(.gray)
                .padding(.top, 4)
        }
        .padding()
        .background(Color(.systemBackground))
    }
    
    @ViewBuilder
    private var userInfoSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Posted by")
                .font(.caption)
                .foregroundColor(.gray)
                .padding(.horizontal)
                .padding(.bottom, 8)
            
            NavigationLink(destination: EnhancedProfileView(userId: post.userId)) {
                HStack(spacing: 12) {
                    UserProfileImage(imageURL: posterInfo?.profileImageURL ?? post.userProfileImage, userName: posterInfo?.name ?? post.userName)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        // User Name
                        Text(posterInfo?.name ?? post.userName ?? "Unknown User")
                            .font(.headline)
                            .foregroundColor(.primary)
                        
                        // Rating
                        HStack(spacing: 4) {
                            UnifiedStarRatingView(rating: posterInfo?.rating ?? 0.0, maxRating: 5, starSize: 12)
                            Text("(\(posterInfo?.reviewCount ?? 0))")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        
                        // Member Since
                        if let createdAt = posterInfo?.createdAt {
                            Text("Member since \(createdAt, formatter: yearFormatter)")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    
                    Spacer()
                    
                    Image(systemName: "chevron.right")
                        .foregroundColor(.gray)
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
            }
        }
        .padding()
        .background(Color(.systemBackground))
    }
    
    @ViewBuilder
    private var actionButtonsSection: some View {
        HStack(spacing: 20) {
            PostActionButton(
                icon: isSaved ? "bookmark.fill" : "bookmark",
                title: isSaved ? "Saved" : "Save",
                color: isSaved ? .blue : .gray,
                action: { toggleSave() }
            )
            
            PostActionButton(
                icon: "square.and.arrow.up",
                title: "Share",
                color: .gray,
                action: { showingShareSheet = true }
            )
            
            PostActionButton(
                icon: "flag",
                title: "Report",
                color: .gray,
                action: {
                    // TODO: Implement report functionality
                }
            )
        }
        .padding()
        .background(Color(.systemBackground))
    }
    
    @ViewBuilder
    private var bottomActionButtons: some View {
        VStack {
            Spacer()
            HStack(spacing: 12) {
                Button(action: {
                    if post.userId != firebase.currentUser?.id {
                        showingMessageView = true
                    }
                }) {
                    Label("Message", systemImage: "message.fill")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(post.userId == firebase.currentUser?.id ? Color.gray : Color.blue)
                        .cornerRadius(12)
                }
                .disabled(post.userId == firebase.currentUser?.id)
            }
            .padding()
            .background(
                Color(.systemBackground)
                    .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: -5)
            )
        }
    }
    
    // MARK: - Helper Functions
    
    private func categoryIcon(for category: ServiceCategory) -> String {
        switch category {
        case .cleaning: return "sparkles"
        case .tutoring: return "book.fill"
        case .delivery: return "shippingbox.fill"
        case .electrical: return "bolt.fill"
        case .plumbing: return "drop.fill"
        case .carpentry: return "hammer.fill"
        case .painting: return "paintbrush.fill"
        case .landscaping: return "leaf.fill"
        case .moving: return "box.truck.fill"
        case .technology: return "desktopcomputer"
        case .other: return "ellipsis.circle.fill"
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
    
    private func loadPosterInfo() async {
        do {
            posterInfo = try await firebase.loadUserWithCache(userId: post.userId)
        } catch {
            print("Error loading poster info: \(error)")
        }
    }
    
    private func checkSaveStatus() async {
        guard let userId = firebase.currentUser?.id else { return }
        
        do {
            let savedItems = try await firebase.db.collection("savedItems")
                .whereField("userId", isEqualTo: userId)
                .whereField("itemId", isEqualTo: post.id ?? "")
                .whereField("itemType", isEqualTo: "post")
                .getDocuments()
            
            isSaved = !savedItems.documents.isEmpty
        } catch {
            print("Error checking save status: \(error)")
        }
    }
    
    private func toggleSave() {
        guard let userId = firebase.currentUser?.id,
              let postId = post.id else { return }
        
        Task {
            do {
                if isSaved {
                    // Remove from saved
                    let savedItems = try await firebase.db.collection("savedItems")
                        .whereField("userId", isEqualTo: userId)
                        .whereField("itemId", isEqualTo: postId)
                        .getDocuments()
                    
                    for document in savedItems.documents {
                        try await document.reference.delete()
                    }
                    
                    isSaved = false
                } else {
                    // Add to saved
                    let savedItem = SavedItem(
                        userId: userId,
                        itemId: postId,
                        itemType: .post
                    )
                    
                    try firebase.db.collection("savedItems").addDocument(from: savedItem)
                    isSaved = true
                }
            } catch {
                print("Error toggling save: \(error)")
            }
        }
    }
    
    private func deletePost() async {
        isDeleting = true
        
        do {
            guard let postId = post.id else { return }
            try await firebase.db.collection("posts").document(postId).delete()
            dismiss()
        } catch {
            print("Error deleting post: \(error)")
            isDeleting = false
        }
    }
}

// MARK: - Supporting Views (No duplicates)

struct UserProfileImage: View {
    let imageURL: String?
    let userName: String?
    
    var body: some View {
        if let imageURL = imageURL {
            AsyncImage(url: URL(string: imageURL)) { image in
                image
                    .resizable()
                    .scaledToFill()
            } placeholder: {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .overlay(
                        Image(systemName: "person.fill")
                            .foregroundColor(.gray)
                    )
            }
            .frame(width: 60, height: 60)
            .clipShape(Circle())
        } else {
            Circle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 60, height: 60)
                .overlay(
                    Text(String(userName?.first ?? "U"))
                        .font(.title3)
                        .foregroundColor(.white)
                )
        }
    }
}

struct PostActionButton: View {
    let icon: String
    let title: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(color)
                Text(title)
                    .font(.caption)
                    .foregroundColor(color)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
    }
}

// Note: ShareSheet removed - using UnifiedShareSheet from SharedComponents.swift
// Note: StarRatingView removed - using UnifiedStarRatingView from SharedComponents.swift
