// ProfileSupportingViews.swift
// Complete file with all supporting views for Profile
// Path: ClaudeHustlerFirebase/Views/Profile/ProfileSupportingViews.swift

import SwiftUI
import FirebaseFirestore
import FirebaseStorage
import PhotosUI

// MARK: - Service Post Row
struct ServicePostRow: View {
    let post: ServicePost
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(post.title)
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Text(post.description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                
                HStack {
                    if let price = post.price {
                        Text("$\(Int(price))")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.green)
                    }
                    
                    Spacer()
                    
                    Text(post.isRequest ? "REQUEST" : "OFFER")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundColor(post.isRequest ? .orange : .blue)
                }
            }
            
            Spacer()
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(10)
    }
}

// MARK: - Portfolio Card View
struct PortfolioCardView: View {
    let card: PortfolioCard
    let isOwner: Bool
    
    @State private var showingGallery = false
    @State private var showingDeleteConfirmation = false
    
    var body: some View {
        Button(action: { showingGallery = true }) {
            VStack(alignment: .leading, spacing: 6) {
                // Cover Image
                if let coverURL = card.coverImageURL {
                    AsyncImage(url: URL(string: coverURL)) { image in
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: 120, height: 160)
                            .clipped()
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.2))
                            .frame(width: 120, height: 160)
                            .overlay(
                                ProgressView()
                            )
                    }
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 120, height: 160)
                        .overlay(
                            Image(systemName: "photo")
                                .foregroundColor(.gray)
                        )
                }
                
                // Title
                Text(card.title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .foregroundColor(.primary)
                    .frame(width: 120, alignment: .leading)
            }
            .cornerRadius(12)
        }
        .fullScreenCover(isPresented: $showingGallery) {
            PortfolioGalleryView(card: card, isOwner: isOwner)
        }
    }
    
    private func deletePortfolio() async {
        guard let cardId = card.id else { return }
        
        do {
            try await Firestore.firestore()
                .collection("portfolioCards")
                .document(cardId)
                .delete()
            
            // Optionally refresh the parent view
        } catch {
            print("Error deleting portfolio: \(error)")
        }
    }
}

// MARK: - Create Portfolio Card View
struct CreatePortfolioCardView: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var firebase = FirebaseService.shared
    
    @State private var title = ""
    @State private var description = ""
    @State private var selectedImages: [UIImage] = []
    @State private var showingImagePicker = false
    @State private var isCreating = false
    @State private var selectedCoverIndex = 0
    
    var body: some View {
        NavigationView {
            Form {
                Section("Portfolio Details") {
                    TextField("Title", text: $title)
                    
                    TextField("Description", text: $description, axis: .vertical)
                        .lineLimit(3...6)
                }
                
                Section("Images") {
                    Button(action: { showingImagePicker = true }) {
                        Label("Select Images", systemImage: "photo.on.rectangle.angled")
                    }
                    
                    if !selectedImages.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 10) {
                                ForEach(Array(selectedImages.enumerated()), id: \.offset) { index, image in
                                    VStack(spacing: 4) {
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 100, height: 100)
                                            .clipped()
                                            .cornerRadius(8)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .stroke(selectedCoverIndex == index ? Color.blue : Color.clear, lineWidth: 2)
                                            )
                                            .onTapGesture {
                                                selectedCoverIndex = index
                                            }
                                        
                                        if selectedCoverIndex == index {
                                            Text("Cover")
                                                .font(.caption2)
                                                .foregroundColor(.blue)
                                        }
                                    }
                                }
                            }
                        }
                        
                        Text("Tap an image to set as cover")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Create Portfolio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Create") {
                        Task {
                            await createPortfolio()
                        }
                    }
                    .disabled(title.isEmpty || selectedImages.isEmpty || isCreating)
                }
            }
            .sheet(isPresented: $showingImagePicker) {
                UnifiedImagePicker(images: $selectedImages, singleImage: .constant(nil))
            }
            .disabled(isCreating)
        }
    }
    
    private func createPortfolio() async {
        guard let userId = firebase.currentUser?.id else { return }
        isCreating = true
        
        do {
            // Upload images
            var imageURLs: [String] = []
            var coverImageURL: String?
            
            for (index, image) in selectedImages.enumerated() {
                let path = "portfolio/\(userId)/\(UUID().uuidString).jpg"
                let url = try await firebase.uploadImage(image, path: path)
                
                if index == selectedCoverIndex {
                    coverImageURL = url
                } else {
                    imageURLs.append(url)
                }
            }
            
            // Create portfolio card
            let portfolioCard = PortfolioCard(
                userId: userId,
                title: title,
                coverImageURL: coverImageURL,
                mediaURLs: imageURLs,
                description: description.isEmpty ? nil : description
            )
            
            try firebase.db.collection("portfolioCards").addDocument(from: portfolioCard)
            
            dismiss()
        } catch {
            print("Error creating portfolio card: \(error)")
            isCreating = false
        }
    }
}

// MARK: - Review Card
struct ReviewCard: View {
    let review: Review
    let isProfileOwner: Bool
    @State private var showingReplyForm = false
    @State private var showingEditForm = false
    @State private var helpfulCount: Int
    @State private var isHelpful: Bool
    @State private var isUpdating = false
    @StateObject private var firebase = FirebaseService.shared
    
    init(review: Review, isProfileOwner: Bool) {
        self.review = review
        self.isProfileOwner = isProfileOwner
        _helpfulCount = State(initialValue: review.helpfulVotes.count)
        _isHelpful = State(initialValue: false)
    }
    
    var isOwnReview: Bool {
        review.reviewerId == firebase.currentUser?.id
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Reviewer Info
            reviewerSection
            
            // Review Text
            reviewTextSection
            
            // Review Images
            if !review.mediaURLs.isEmpty {
                reviewImagesSection
            }
            
            // Reply if exists
            if let reply = review.reply {
                replySection(reply: reply)
            }
            
            // Action Buttons
            actionButtonsSection
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .opacity(isUpdating ? 0.6 : 1.0)
        .sheet(isPresented: $showingReplyForm) {
            ReplyToReviewView(reviewId: review.id ?? "")
        }
        .sheet(isPresented: $showingEditForm) {
            EditReviewView(review: review)
        }
        .onAppear {
            isHelpful = review.helpfulVotes.contains(firebase.currentUser?.id ?? "")
        }
    }
    
    // MARK: - Subviews
    
    @ViewBuilder
    private var reviewerSection: some View {
        Group {
            if !isOwnReview {
                NavigationLink(destination: EnhancedProfileView(userId: review.reviewerId)) {
                    reviewerInfoView
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                reviewerInfoView
            }
        }
    }
    
    @ViewBuilder
    private var reviewerInfoView: some View {
        HStack {
            // Profile image
            profileImageView
            
            // User info and rating
            VStack(alignment: .leading) {
                HStack {
                    Text(review.reviewerName ?? "User")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    
                    if !isOwnReview {
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
                }
                
                HStack(spacing: 4) {
                    UnifiedStarRatingView(rating: Double(review.rating), starSize: 14)
                    if review.isEdited {
                        Text("(edited)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            Spacer()
            
            Text(review.createdAt, style: .date)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
    
    @ViewBuilder
    private var profileImageView: some View {
        if let profileImage = review.reviewerProfileImage, !profileImage.isEmpty {
            AsyncImage(url: URL(string: profileImage)) { image in
                image
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
            } placeholder: {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 40, height: 40)
                    .overlay(
                        ProgressView()
                            .scaleEffect(0.5)
                    )
            }
        } else {
            Circle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 40, height: 40)
                .overlay(
                    Text(String(review.reviewerName?.first ?? "?"))
                        .foregroundColor(.white)
                )
        }
    }
    
    @ViewBuilder
    private var reviewTextSection: some View {
        Text(review.text)
            .font(.body)
            .foregroundColor(.primary)
            .fixedSize(horizontal: false, vertical: true)
    }
    
    @ViewBuilder
    private var reviewImagesSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(review.mediaURLs, id: \.self) { imageURL in
                    AsyncImage(url: URL(string: imageURL)) { image in
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: 80, height: 80)
                            .clipped()
                            .cornerRadius(8)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.gray.opacity(0.2))
                            .frame(width: 80, height: 80)
                            .overlay(ProgressView())
                    }
                }
            }
        }
    }
    
    private func replySection(reply: ReviewReply) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "arrow.turn.down.right")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                
                Text("Owner's Reply")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.secondary)
            }
            
            Text(reply.text)
                .font(.subheadline)
                .padding(8)
                .background(Color.blue.opacity(0.1))
                .cornerRadius(6)
        }
        .padding(.leading, 20)
    }
    
    @ViewBuilder
    private var actionButtonsSection: some View {
        HStack(spacing: 12) {
            // Helpful button
            Button(action: {
                Task { await toggleHelpful() }
            }) {
                HStack(spacing: 4) {
                    Image(systemName: isHelpful ? "hand.thumbsup.fill" : "hand.thumbsup")
                        .font(.caption)
                    Text(helpfulCount > 0 ? "Helpful (\(helpfulCount))" : "Helpful")
                        .font(.caption)
                }
                .foregroundColor(isHelpful ? .blue : .secondary)
            }
            
            // Reply button (for profile owner)
            if isProfileOwner && review.reply == nil {
                Button(action: { showingReplyForm = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.caption)
                        Text("Reply")
                            .font(.caption)
                    }
                    .foregroundColor(.secondary)
                }
            }
            
            // Edit button (for review author)
            if isOwnReview {
                Button(action: { showingEditForm = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "pencil")
                            .font(.caption)
                        Text("Edit")
                            .font(.caption)
                    }
                    .foregroundColor(.secondary)
                }
            }
            
            Spacer()
        }
    }
    
    private func toggleHelpful() async {
        guard let reviewId = review.id else { return }
        isUpdating = true
        
        do {
            let result = try await firebase.toggleHelpfulVote(reviewId: reviewId)
            await MainActor.run {
                isHelpful = result.isHelpful
                helpfulCount = result.count
                isUpdating = false
            }
        } catch {
            print("Error toggling helpful: \(error)")
            await MainActor.run {
                isUpdating = false
            }
        }
    }
}

// MARK: - Create Review View
struct CreateReviewView: View {
    let userId: String
    @Environment(\.dismiss) var dismiss
    @StateObject private var firebase = FirebaseService.shared
    @State private var rating = 5
    @State private var reviewText = ""
    @State private var reviewImages: [UIImage] = []
    @State private var showingImagePicker = false
    @State private var isSubmitting = false
    @State private var showingError = false
    @State private var errorMessage = ""
    
    var body: some View {
        NavigationView {
            Form {
                Section("Rating") {
                    VStack(spacing: 10) {
                        Text("Tap to rate")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        InteractiveStarRating(rating: $rating)
                        
                        Text(ratingText(for: rating))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 8)
                }
                
                Section("Review") {
                    TextEditor(text: $reviewText)
                        .frame(minHeight: 100)
                }
                
                Section("Photos (Optional)") {
                    Button(action: { showingImagePicker = true }) {
                        Label("Add Photos", systemImage: "camera")
                    }
                    
                    if !reviewImages.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 10) {
                                ForEach(Array(reviewImages.enumerated()), id: \.offset) { index, image in
                                    ZStack(alignment: .topTrailing) {
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 80, height: 80)
                                            .clipped()
                                            .cornerRadius(8)
                                        
                                        Button(action: {
                                            reviewImages.remove(at: index)
                                        }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(.white)
                                                .background(Color.black.opacity(0.6))
                                                .clipShape(Circle())
                                        }
                                        .padding(4)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Write Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Submit") {
                        Task {
                            await submitReview()
                        }
                    }
                    .disabled(reviewText.isEmpty || isSubmitting)
                }
            }
            .sheet(isPresented: $showingImagePicker) {
                UnifiedImagePicker(images: $reviewImages, singleImage: .constant(nil))
            }
            .disabled(isSubmitting)
            .alert("Error", isPresented: $showingError) {
                Button("OK") { }
            } message: {
                Text(errorMessage)
            }
        }
    }
    
    private func ratingText(for rating: Int) -> String {
        switch rating {
        case 1: return "Poor"
        case 2: return "Fair"
        case 3: return "Good"
        case 4: return "Very Good"
        case 5: return "Excellent"
        default: return ""
        }
    }
    
    private func submitReview() async {
        isSubmitting = true
        
        do {
            _ = try await firebase.createValidatedReview(
                for: userId,
                rating: rating,
                text: reviewText,
                images: reviewImages
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
            isSubmitting = false
        }
    }
}

// MARK: - Reply/Edit Views
struct ReplyToReviewView: View {
    let reviewId: String
    @Environment(\.dismiss) var dismiss
    @StateObject private var firebase = FirebaseService.shared
    @State private var replyText = ""
    @State private var isSubmitting = false
    
    var body: some View {
        NavigationView {
            Form {
                Section("Your Reply") {
                    TextEditor(text: $replyText)
                        .frame(minHeight: 150)
                }
            }
            .navigationTitle("Reply to Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Send") {
                        Task {
                            isSubmitting = true
                            do {
                                try await firebase.replyToReview(reviewId, replyText: replyText)
                                dismiss()
                            } catch {
                                print("Error replying: \(error)")
                                isSubmitting = false
                            }
                        }
                    }
                    .disabled(replyText.isEmpty || isSubmitting)
                }
            }
        }
    }
}

struct EditReviewView: View {
    let review: Review
    @Environment(\.dismiss) var dismiss
    @StateObject private var firebase = FirebaseService.shared
    @State private var rating: Int
    @State private var reviewText: String
    @State private var isSubmitting = false
    
    init(review: Review) {
        self.review = review
        _rating = State(initialValue: review.rating)
        _reviewText = State(initialValue: review.text)
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section("Rating") {
                    InteractiveStarRating(rating: $rating)
                }
                
                Section("Review") {
                    TextEditor(text: $reviewText)
                        .frame(minHeight: 100)
                }
            }
            .navigationTitle("Edit Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        Task {
                            await updateReview()
                        }
                    }
                    .disabled(reviewText.isEmpty || isSubmitting)
                }
            }
        }
    }
    
    private func updateReview() async {
        guard let reviewId = review.id else { return }
        isSubmitting = true
        
        do {
            try await firebase.editReview(
                reviewId: reviewId,
                newRating: rating,
                newText: reviewText
            )
            dismiss()
        } catch {
            print("Error updating review: \(error)")
            isSubmitting = false
        }
    }
}

// MARK: - Saved Item Cards

struct SavedReelCard: View {
    let reel: Reel
    
    var body: some View {
        NavigationLink(destination: ReelDetailView(reel: reel)) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: URL(string: reel.thumbnailURL ?? reel.videoURL)) { image in
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: UIScreen.main.bounds.width / 3 - 2, height: 180)
                        .clipped()
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: UIScreen.main.bounds.width / 3 - 2, height: 180)
                        .overlay(
                            Image(systemName: "play.rectangle")
                                .foregroundColor(.gray)
                        )
                }
                
                // View count overlay
                HStack(spacing: 4) {
                    Image(systemName: "play.fill")
                        .font(.caption2)
                    Text("\(reel.views)")
                        .font(.caption2)
                }
                .foregroundColor(.white)
                .padding(4)
                .background(Color.black.opacity(0.6))
                .cornerRadius(4)
                .padding(4)
            }
        }
    }
}

struct SavedPostCard: View {
    let post: ServicePost
    
    var body: some View {
        NavigationLink(destination: PostDetailView(post: post)) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(post.title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Text(post.description)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                    
                    HStack {
                        if let price = post.price {
                            Text("$\(Int(price))")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.green)
                        }
                        
                        Spacer()
                        
                        Text(post.isRequest ? "REQUEST" : "OFFER")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundColor(post.isRequest ? .orange : .blue)
                    }
                }
                
                Spacer()
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(10)
        }
    }
}

// MARK: - Edit Profile View
struct EditProfileView: View {
    let user: User
    @Environment(\.dismiss) var dismiss
    @StateObject private var firebase = FirebaseService.shared
    
    @State private var name: String
    @State private var bio: String
    @State private var location: String
    @State private var isServiceProvider: Bool
    @State private var profileImage: UIImage?
    @State private var showingImagePicker = false
    @State private var isSaving = false
    
    init(user: User) {
        self.user = user
        _name = State(initialValue: user.name)
        _bio = State(initialValue: user.bio)
        _location = State(initialValue: user.location)
        _isServiceProvider = State(initialValue: user.isServiceProvider)
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section {
                    HStack {
                        Spacer()
                        
                        Button(action: { showingImagePicker = true }) {
                            ZStack {
                                if let profileImage = profileImage {
                                    Image(uiImage: profileImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 100, height: 100)
                                        .clipShape(Circle())
                                } else if let imageURL = user.profileImageURL {
                                    AsyncImage(url: URL(string: imageURL)) { image in
                                        image
                                            .resizable()
                                            .scaledToFill()
                                    } placeholder: {
                                        Circle()
                                            .fill(Color.gray.opacity(0.3))
                                            .overlay(ProgressView())
                                    }
                                    .frame(width: 100, height: 100)
                                    .clipShape(Circle())
                                } else {
                                    Circle()
                                        .fill(Color.gray.opacity(0.3))
                                        .frame(width: 100, height: 100)
                                        .overlay(
                                            Image(systemName: "camera.fill")
                                                .foregroundColor(.gray)
                                        )
                                }
                                
                                // Camera overlay
                                VStack {
                                    Spacer()
                                    HStack {
                                        Spacer()
                                        Image(systemName: "camera.circle.fill")
                                            .font(.title2)
                                            .foregroundColor(.blue)
                                            .background(Color.white)
                                            .clipShape(Circle())
                                    }
                                }
                                .frame(width: 100, height: 100)
                            }
                        }
                        
                        Spacer()
                    }
                } header: {
                    Text("Profile Photo")
                }
                
                Section("Basic Info") {
                    TextField("Name", text: $name)
                    
                    TextField("Bio", text: $bio, axis: .vertical)
                        .lineLimit(3...6)
                    
                    TextField("Location", text: $location)
                }
                
                Section("Account Type") {
                    Toggle("Service Provider", isOn: $isServiceProvider)
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        Task {
                            await saveProfile()
                        }
                    }
                    .disabled(name.isEmpty || isSaving)
                }
            }
            .sheet(isPresented: $showingImagePicker) {
                UnifiedImagePicker(images: .constant([]), singleImage: $profileImage)
            }
            .disabled(isSaving)
        }
    }
    
    private func saveProfile() async {
        guard let userId = user.id else { return }
        isSaving = true
        
        do {
            var updateData: [String: Any] = [
                "name": name,
                "bio": bio,
                "location": location,
                "isServiceProvider": isServiceProvider,
                "lastActive": Date()
            ]
            
            // Upload profile image if changed
            if let profileImage = profileImage {
                let path = "profiles/\(userId)/avatar.jpg"
                let imageURL = try await firebase.uploadImage(profileImage, path: path)
                updateData["profileImageURL"] = imageURL
            }
            
            try await firebase.db.collection("users")
                .document(userId)
                .updateData(updateData)
            
            // Update local user - Fixed: Use public method instead
            // Remove this line as we can't access private loadUser
            // The profile will refresh when user navigates back
            
            dismiss()
        } catch {
            print("Error saving profile: \(error)")
            isSaving = false
        }
    }
}

// MARK: - Reel Detail View Placeholder
struct ReelDetailView: View {
    let reel: Reel
    
    var body: some View {
        // This is a placeholder - implement your full reel detail view here
        Text("Reel: \(reel.title)")
            .navigationTitle("Reel")
    }
}
