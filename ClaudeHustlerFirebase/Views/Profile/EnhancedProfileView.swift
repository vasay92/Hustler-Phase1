// EnhancedProfileView.swift
// Fixed version with all build errors resolved
// Path: ClaudeHustlerFirebase/Views/Profile/EnhancedProfileView.swift

import SwiftUI
import FirebaseFirestore

struct EnhancedProfileView: View {
    let userId: String
    
    @StateObject private var firebase = FirebaseService.shared
    @State private var user: User?
    @State private var isOwnProfile = false
    @State private var isFollowing = false
    @State private var selectedTab = 0
    @State private var showingEditProfile = false
    @State private var showingMessageView = false
    @State private var showingReviewForm = false
    @State private var showingCreateCard = false
    
    // Portfolio Data
    @State private var portfolioCards: [PortfolioCard] = []
    @State private var userPosts: [ServicePost] = []
    @State private var savedReels: [Reel] = []
    @State private var savedPosts: [ServicePost] = []
    
    // Reviews Data
    @State private var reviews: [Review] = []
    @State private var expandedReviews = false
    @State private var reviewStats: (average: Double, count: Int, breakdown: [Int: Int]) = (0.0, 0, [:])
    @State private var isRefreshingReviews = false
    @State private var reviewsUpdateTrigger = false // New trigger for review updates
    
    private var displayedReviews: [Review] {
        expandedReviews ? reviews : Array(reviews.prefix(3))
    }
    
    private var joinedDateText: String {
        guard let createdAt = user?.createdAt else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return "Joined \(formatter.string(from: createdAt))"
    }
    
    private var lastActiveText: String {
        guard let lastActive = user?.lastActive else { return "" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return "Active \(formatter.localizedString(for: lastActive, relativeTo: Date()))"
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                ScrollView {
                    VStack(spacing: 20) {
                        // Header Section
                        headerSection
                            .padding(.top, 10)
                        
                        // Stats Section
                        statsSection
                        
                        // Portfolio Section with Tabs
                        portfolioSection
                        
                        // Reviews Section
                        if !isOwnProfile || !reviews.isEmpty {
                            reviewsSection
                        }
                        
                        // Action Buttons (for other users' profiles)
                        if !isOwnProfile {
                            actionButtonsSection
                        }
                    }
                    .padding(.bottom, 30)
                }
                .refreshable {
                    await refreshProfileData()
                }
                
                // Floating Add Button for Portfolio (only on My Work tab)
                if isOwnProfile && selectedTab == 0 {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button(action: { showingCreateCard = true }) {
                                Image(systemName: "plus")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                    .frame(width: 56, height: 56)
                                    .background(Color.blue)
                                    .clipShape(Circle())
                                    .shadow(radius: 8)
                            }
                            .padding()
                        }
                    }
                }
            }
        }
        .navigationBarHidden(true)
        .task {
            await loadProfileData()
        }
        .sheet(isPresented: $showingEditProfile) {
            EditProfileView(user: user ?? User(id: userId, email: "", name: ""))
        }
        .sheet(isPresented: $showingReviewForm) {
            CreateReviewView(userId: userId)
        }
        .sheet(isPresented: $showingCreateCard) {
            CreatePortfolioCardView()
        }
        .fullScreenCover(isPresented: $showingMessageView) {
            if !isOwnProfile {
                ChatView(recipientId: userId)
            }
        }
        // Fixed: Using a boolean trigger instead of onChange
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ReviewsUpdated"))) { _ in
            reviewsUpdateTrigger.toggle()
        }
        .onChange(of: reviewsUpdateTrigger) { _ in
            Task {
                await updateReviewStats()
            }
        }
    }
    
    // MARK: - View Components
    
    @ViewBuilder
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Profile Row
            HStack(alignment: .top, spacing: 16) {
                // Profile Image
                if let imageURL = user?.profileImageURL {
                    AsyncImage(url: URL(string: imageURL)) { image in
                        image
                            .resizable()
                            .scaledToFill()
                    } placeholder: {
                        Circle()
                            .fill(Color.gray.opacity(0.3))
                            .overlay(ProgressView())
                    }
                    .frame(width: 80, height: 80)
                    .clipShape(Circle())
                } else {
                    Circle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 80, height: 80)
                        .overlay(
                            Text(String(user?.name.first ?? "?"))
                                .font(.largeTitle)
                                .foregroundColor(.white)
                        )
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    // Name & Edit Button
                    HStack {
                        Text(user?.name ?? "Loading...")
                            .font(.title2)
                            .fontWeight(.bold)
                        
                        if isOwnProfile {
                            Button(action: { showingEditProfile = true }) {
                                Text("Edit Profile")
                                    .font(.caption)
                                    .foregroundColor(.blue)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(Color.blue, lineWidth: 1)
                                    )
                            }
                        }
                    }
                    
                    // Rating with enhanced display
                    HStack(spacing: 4) {
                        if reviewStats.count > 0 {
                            UnifiedStarRatingView(rating: reviewStats.average, starSize: 14)
                            Text(String(format: "%.1f", reviewStats.average))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Text("(\(reviewStats.count) reviews)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else {
                            Text("No ratings yet")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .onTapGesture {
                        if !reviews.isEmpty {
                            withAnimation {
                                expandedReviews = true
                            }
                        }
                    }
                    
                    // Joined & Last Active
                    VStack(alignment: .leading, spacing: 2) {
                        Text(joinedDateText)
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        if !isOwnProfile {
                            Text(lastActiveText)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal)
            
            // Bio
            if let bio = user?.bio, !bio.isEmpty {
                Text(bio)
                    .font(.subheadline)
                    .foregroundColor(.primary)
                    .padding(.horizontal)
            }
            
            // Location & Provider Status
            HStack {
                if let location = user?.location, !location.isEmpty {
                    Label(location, systemImage: "location")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                if user?.isServiceProvider == true {
                    Label("Service Provider", systemImage: "checkmark.seal.fill")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
            }
            .padding(.horizontal)
        }
    }
    
    @ViewBuilder
    private var statsSection: some View {
        VStack(spacing: 0) {
            Divider()
            
            HStack(spacing: 0) {
                // Services
                VStack(spacing: 4) {
                    Text("\(user?.completedServices ?? 0)")
                        .font(.headline)
                    Text("Services")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                
                Divider()
                    .frame(height: 40)
                
                // Times Booked
                VStack(spacing: 4) {
                    Text("\(user?.timesBooked ?? 0)")
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text("Bookings")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                
                Divider()
                    .frame(height: 40)
                
                // Followers
                VStack(spacing: 4) {
                    Text("\(user?.followers.count ?? 0)")
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text("Followers")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                
                Divider()
                    .frame(height: 40)
                
                // Following
                VStack(spacing: 4) {
                    Text("\(user?.following.count ?? 0)")
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text("Following")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 12)
            
            Divider()
        }
    }
    
    @ViewBuilder
    private var portfolioSection: some View {
        VStack(spacing: 0) {
            // Tab Selector
            HStack(spacing: 0) {
                TabButton(title: "My Work", isSelected: selectedTab == 0) {
                    selectedTab = 0
                }
                
                TabButton(title: "My Posts", isSelected: selectedTab == 1) {
                    selectedTab = 1
                }
                
                // These tabs only show for own profile
                if isOwnProfile {
                    TabButton(title: "Saved Reels", isSelected: selectedTab == 2) {
                        selectedTab = 2
                    }
                    
                    TabButton(title: "Saved Posts", isSelected: selectedTab == 3) {
                        selectedTab = 3
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, 10)
            
            // Content based on selected tab
            if selectedTab == 0 {
                // My Work (Portfolio Cards)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(portfolioCards) { card in
                            PortfolioCardView(card: card, isOwner: isOwnProfile)
                        }
                        
                        if portfolioCards.isEmpty && isOwnProfile {
                            Text("Tap + to add your work")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                                .padding(.horizontal, 20)
                        } else if portfolioCards.isEmpty && !isOwnProfile {
                            Text("No portfolio items yet")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                                .padding(.horizontal, 20)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }
            } else if selectedTab == 1 {
                // My Posts
                if userPosts.isEmpty {
                    EmptyStateView(
                        icon: "briefcase",
                        title: "No Posts Yet",
                        subtitle: isOwnProfile ? "Your service posts will appear here" : "No posts from this user"
                    )
                    .padding(.vertical, 40)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(userPosts) { post in
                            NavigationLink(destination: PostDetailView(post: post)) {
                                ServicePostRow(post: post)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }
            } else if selectedTab == 2 {
                // Saved Reels
                if savedReels.isEmpty {
                    EmptyStateView(
                        icon: "bookmark",
                        title: "No Saved Reels",
                        subtitle: "Reels you save will appear here"
                    )
                    .padding(.vertical, 40)
                } else {
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 1),
                        GridItem(.flexible(), spacing: 1),
                        GridItem(.flexible(), spacing: 1)
                    ], spacing: 1) {
                        ForEach(savedReels) { reel in
                            SavedReelCard(reel: reel)
                        }
                    }
                    .padding(.horizontal, -16)
                }
            } else if selectedTab == 3 {
                // Saved Posts
                if savedPosts.isEmpty {
                    EmptyStateView(
                        icon: "bookmark",
                        title: "No Saved Posts",
                        subtitle: "Posts you save will appear here"
                    )
                    .padding(.vertical, 40)
                } else {
                    VStack(spacing: 10) {
                        ForEach(savedPosts) { post in
                            SavedPostCard(post: post)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }
            }
        }
    }
    
    @ViewBuilder
    private var reviewsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Reviews")
                        .font(.headline)
                    
                    // Rating breakdown
                    if reviewStats.count > 0 {
                        HStack(spacing: 4) {
                            UnifiedStarRatingView(rating: reviewStats.average, starSize: 14)
                            Text(String(format: "%.1f", reviewStats.average))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Text("(\(reviewStats.count))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Spacer()
                
                if !isOwnProfile {
                    Button(action: { showingReviewForm = true }) {
                        Label("Write Review", systemImage: "square.and.pencil")
                            .font(.caption)
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.blue)
                            .cornerRadius(8)
                    }
                }
            }
            .padding(.horizontal)
            
            // Rating breakdown bars
            if reviewStats.count > 0 {
                VStack(spacing: 4) {
                    ForEach((1...5).reversed(), id: \.self) { rating in
                        HStack(spacing: 8) {
                            Text("\(rating)")
                                .font(.caption)
                                .frame(width: 15)
                            
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundColor(.orange)
                            
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color.gray.opacity(0.2))
                                        .frame(height: 8)
                                    
                                    let percentage = CGFloat(reviewStats.breakdown[rating] ?? 0) / CGFloat(reviewStats.count)
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color.orange)
                                        .frame(width: geometry.size.width * percentage, height: 8)
                                        .animation(.easeInOut(duration: 0.3), value: percentage)
                                }
                            }
                            .frame(height: 8)
                            
                            Text("\(reviewStats.breakdown[rating] ?? 0)")
                                .font(.caption)
                                .frame(width: 30, alignment: .trailing)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            
            if reviews.isEmpty {
                EmptyStateView(
                    icon: "star",
                    title: "No Reviews Yet",
                    subtitle: isOwnProfile ? "Reviews from customers will appear here" : "Be the first to leave a review"
                )
                .padding(.vertical, 30)
            } else {
                VStack(spacing: 12) {
                    ForEach(displayedReviews) { review in
                        ReviewCard(review: review, isProfileOwner: isOwnProfile)
                            .transition(.asymmetric(
                                insertion: .scale.combined(with: .opacity),
                                removal: .scale.combined(with: .opacity)
                            ))
                    }
                    
                    if reviews.count > 3 && !expandedReviews {
                        Button(action: {
                            withAnimation {
                                expandedReviews = true
                            }
                        }) {
                            Text("Show All Reviews (\(reviews.count))")
                                .font(.subheadline)
                                .foregroundColor(.blue)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                    } else if expandedReviews && reviews.count > 3 {
                        Button(action: {
                            withAnimation {
                                expandedReviews = false
                            }
                        }) {
                            Text("Show Less")
                                .font(.subheadline)
                                .foregroundColor(.blue)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }
    
    @ViewBuilder
    private var actionButtonsSection: some View {
        HStack(spacing: 12) {
            Button(action: {
                showingMessageView = true
            }) {
                Label("Message", systemImage: "message.fill")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(12)
            }
            
            Button(action: { toggleFollow() }) {
                Label(isFollowing ? "Following" : "Follow", systemImage: isFollowing ? "checkmark" : "plus")
                    .font(.headline)
                    .foregroundColor(isFollowing ? .primary : .white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(isFollowing ? Color.gray.opacity(0.2) : Color.blue)
                    .cornerRadius(12)
            }
        }
        .padding(.horizontal)
    }
    
    // MARK: - Functions
    
    private func loadProfileData() async {
        isOwnProfile = (userId == firebase.currentUser?.id)
        
        do {
            // Load user
            user = try await firebase.loadUserWithCache(userId: userId)
            
            // Load portfolio
            await loadPortfolioCards()
            
            // Load posts
            await loadUserPosts()
            
            // Load reviews
            await loadReviews()
            
            // Check follow status
            if !isOwnProfile {
                checkFollowStatus()
            }
            
            // Load saved items if own profile
            if isOwnProfile {
                await loadSavedItems()
            }
        } catch {
            print("Error loading profile: \(error)")
        }
    }
    
    private func refreshProfileData() async {
        isRefreshingReviews = true
        await loadProfileData()
        isRefreshingReviews = false
    }
    
    private func loadPortfolioCards() async {
        portfolioCards = await firebase.loadPortfolioCards(for: userId)
    }
    
    private func loadUserPosts() async {
        do {
            let posts = try await firebase.db.collection("posts")
                .whereField("userId", isEqualTo: userId)
                .order(by: "createdAt", descending: true)
                .getDocuments()
            
            userPosts = posts.documents.compactMap { try? $0.data(as: ServicePost.self) }
        } catch {
            print("Error loading posts: \(error)")
        }
    }
    
    private func loadReviews() async {
        reviews = await firebase.loadReviews(for: userId)
        await updateReviewStats()
        // Trigger the update notification
        NotificationCenter.default.post(name: Notification.Name("ReviewsUpdated"), object: nil)
    }
    
    private func updateReviewStats() async {
        reviewStats = await firebase.getReviewStats(for: userId)
    }
    
    private func loadSavedItems() async {
        guard let currentUserId = firebase.currentUser?.id else { return }
        
        do {
            let savedItemDocs = try await firebase.db.collection("savedItems")
                .whereField("userId", isEqualTo: currentUserId)
                .getDocuments()
            
            let savedItems = savedItemDocs.documents.compactMap { try? $0.data(as: SavedItem.self) }
            
            // Load saved reels
            let reelIds = savedItems.filter { $0.itemType == .reel }.map { $0.itemId }
            if !reelIds.isEmpty {
                let reelDocs = try await firebase.db.collection("reels")
                    .whereField(FieldPath.documentID(), in: reelIds)
                    .getDocuments()
                savedReels = reelDocs.documents.compactMap { try? $0.data(as: Reel.self) }
            }
            
            // Load saved posts
            let postIds = savedItems.filter { $0.itemType == .post }.map { $0.itemId }
            if !postIds.isEmpty {
                let postDocs = try await firebase.db.collection("posts")
                    .whereField(FieldPath.documentID(), in: postIds)
                    .getDocuments()
                savedPosts = postDocs.documents.compactMap { try? $0.data(as: ServicePost.self) }
            }
        } catch {
            print("Error loading saved items: \(error)")
        }
    }
    
    private func checkFollowStatus() {
        guard let currentUserId = firebase.currentUser?.id else { return }
        isFollowing = user?.followers.contains(currentUserId) ?? false
    }
    
    private func toggleFollow() {
        guard let currentUserId = firebase.currentUser?.id else { return }
        
        Task {
            do {
                if isFollowing {
                    // Fixed: Added try
                    try await firebase.unfollowUser(userId)
                } else {
                    // Fixed: Added try
                    try await firebase.followUser(userId)
                }
                isFollowing.toggle()
                
                // Update local count
                if isFollowing {
                    user?.followers.append(currentUserId)
                } else {
                    user?.followers.removeAll { $0 == currentUserId }
                }
            } catch {
                print("Error toggling follow: \(error)")
            }
        }
    }
}

// MARK: - Supporting Views (No duplicates)

struct TabButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? .primary : .gray)
                
                Rectangle()
                    .fill(isSelected ? Color.blue : Color.clear)
                    .frame(height: 2)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// Note: StarRatingView and EmptyStateView removed - using unified versions from SharedComponents.swift
