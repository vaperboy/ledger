import Foundation
import SwiftUI

enum MBGlyph {
    static let ledgerMark = "M7 3.5 V17.5 C7 18.83 7.67 19.5 9 19.5 H21"
    static let rocket = "M12 3 C14.8 5 16.3 8.2 16.3 11.8 L14.8 16 H9.2 L7.7 11.8 C7.7 8.2 9.2 5 12 3 Z M12 8.3 A1.7 1.7 0 1 0 12 11.7 A1.7 1.7 0 1 0 12 8.3 M9.2 16 L7.5 19.5 L12 18 L16.5 19.5 L14.8 16"
    static let coin = "M11 4 A6 8 0 1 0 11 20 A6 8 0 1 0 11 4 M11 4 H13 A6 8 0 0 1 13 20 H11 M11 8.5 V15.5"
    static let coinIn = "M12 3 A3 3 0 1 0 12 9 A3 3 0 1 0 12 3 M12 11 V16 M9.5 13.5 L12 16 L14.5 13.5 M4 15 V20 H20 V15"
    static let coinOut = "M12 3 A3 3 0 1 0 12 9 A3 3 0 1 0 12 3 M12 16 V11 M9.5 13.5 L12 11 L14.5 13.5 M4 15 V20 H20 V15"
    static let crest = "M12 3 L19.5 5.5 V11 C19.5 15.8 16.4 19.3 12 21 C7.6 19.3 4.5 15.8 4.5 11 V5.5 Z"
    static let gavel = "M5 20 H13 M9 20 V15 M6 9 L12 3 L16 7 L10 13 Z M14 9 L19 14"
    static let scales = "M12 4 V20 M8 20 H16 M5 7 H19 M5 7 L2.5 13 M5 7 L7.5 13 M2.5 13 C3 15.5 7 15.5 7.5 13 Z M19 7 L16.5 13 M19 7 L21.5 13 M16.5 13 C17 15.5 21 15.5 21.5 13 Z"
    static let ballotBox = "M4 12 H20 V20 H4 Z M8 12 L6 5 H18 L16 12 M10 8 H14"
    static let podium = "M3 20 H21 M8 20 V12 H16 V20 M12 12 V6 M12 6 L16 8 L12 10"
    static let dome = "M4 20 H20 M6 20 V11 M10 20 V11 M14 20 V11 M18 20 V11 M3 11 H21 L12 4 Z"
    static let boardTable = "M8 8 H16 A2 2 0 0 1 18 10 V14 A2 2 0 0 1 16 16 H8 A2 2 0 0 1 6 14 V10 A2 2 0 0 1 8 8 Z M9 3.7 A1.3 1.3 0 1 0 9 6.3 A1.3 1.3 0 1 0 9 3.7 M15 3.7 A1.3 1.3 0 1 0 15 6.3 A1.3 1.3 0 1 0 15 3.7 M9 17.7 A1.3 1.3 0 1 0 9 20.3 A1.3 1.3 0 1 0 9 17.7 M15 17.7 A1.3 1.3 0 1 0 15 20.3 A1.3 1.3 0 1 0 15 17.7 M3.5 10.7 A1.3 1.3 0 1 0 3.5 13.3 A1.3 1.3 0 1 0 3.5 10.7 M20.5 10.7 A1.3 1.3 0 1 0 20.5 13.3 A1.3 1.3 0 1 0 20.5 10.7"
    static let handshake = "M2.5 9 L6.5 7 L10 10.5 M21.5 9 L17.5 7 L12.5 8.5 L9.5 11.5 C8.8 12.2 9.8 13.6 10.8 13 L13 11.5 M6.5 7 V14.5 L11 18.5 C11.7 19.1 12.8 18.6 12.6 17.7 M17.5 7 V14.5 L13.5 18"
    static let stamp = "M9 3.5 H15 V7 C15 9 13.5 9.5 13.5 11 H10.5 C10.5 9.5 9 9 9 7 Z M5 11 H19 V15 H5 Z M5 18.5 H19"
    static let till = "M4 11 H20 V20 H4 Z M6 11 V7 H14 V11 M15 11 V5 H19 V11 M7 14 H9 M11 14 H13 M15 14 H17 M7 17 H17"
    static let forSale = "M6 21 V4 M6 5 H19 M9 5 V8 M16 5 V8 M8 8 H18 V15 H8 Z M11 11.5 H15"
    static let lockedScreen = "M3 4.5 H21 V16 H3 Z M9 20 H15 M12 16 V20 M10 9.5 V8.5 A2 2 0 0 1 14 8.5 V9.5 M9 9.5 H15 V13.5 H9 Z"
    static let tornPaper = "M5 3 H11 L10 7 L12 10 L10.5 14 L12 18 L11 21 H5 Z M14 3 H19 V21 H15 L16 18 L14.5 14 L16 10 L14 7 Z"
    static let licence = "M10.5 15 H3.5 V4 H20.5 V15 H18.5 M7 8 H17 M7 11 H11 M14.5 11.5 A2.5 2.5 0 1 0 14.5 16.5 A2.5 2.5 0 1 0 14.5 11.5 M13 16 L12 21 L14.5 19.5 L17 21 L16 16"
    static let chartDown = "M4 6 L9 12 L13 9 L20 18 M15 18 H20 V13"
    static let factory = "M3 20 V11 L8 14 V11 L13 14 V11 L18 14 V4 H21 V20 Z M7 17 H9 M12 17 H14 M16 17 H18"
    static let emptyTray = "M3 13 L6 6 H18 L21 13 V19 H3 Z M3 13 H8.5 L10 15.5 H14 L15.5 13 H21"
    static let brokenLink = "M10 14 L7.5 16.5 A3.2 3.2 0 0 1 3 12 L5.5 9.5 M14 10 L16.5 7.5 A3.2 3.2 0 0 1 21 12 L18.5 14.5 M8 6 L9 3.5 M5 7.5 L3 6 M16 18 L15 20.5 M19 16.5 L21 18"
    static let contactless = "M6.83 9.17 A4 4 0 0 1 6.83 14.83 M8.95 7.05 A7 7 0 0 1 8.95 16.95 M11.07 4.93 A10 10 0 0 1 11.07 19.07 M13.19 2.81 A13 13 0 0 1 13.19 21.19"
    static let emptySearch = "M10.5 4 A6.5 6.5 0 1 0 10.5 17 A6.5 6.5 0 1 0 10.5 4 M15.3 15.3 L20.5 20.5"
    static let emptyTeam = "M9 8.5 A3 3 0 1 0 9 2.5 A3 3 0 1 0 9 8.5 M3 20 V17 A4 4 0 0 1 7 13 H11 A4 4 0 0 1 15 17 V20 M17 4 A3 3 0 0 1 17 10 M18.5 13.5 A4 4 0 0 1 21 17 V20"
    static let emptyApplicants = "M5 3 H15 L19 7 V21 H5 Z M15 3 V7 H19 M9 12 A2 2 0 1 0 9 16 A2 2 0 1 0 9 12 M13 16 H16 M13 12.5 H16 M8 20 V19 A1 1 0 0 1 9 18 H9"
    static let emptyContracts = "M5 3 H19 V21 H5 Z M8.5 8 H15.5 M8.5 11.5 H15.5 M8.5 15 H12 M13 18.5 C14 16.5 15 16.5 15.5 18 C16 19 17 17.5 17.5 17"
    static let emptyProjects = "M3 20 H21 M5 20 V9 L12 4 L19 9 V20 M9 20 V14 H15 V20 M12 4 V2"
    static let emptyLicences = "M3 5 H21 V19 H3 Z M6 9 H11 M6 12 H11 M6 15 H9 M14 9 A2.5 2.5 0 1 0 14 14 A2.5 2.5 0 1 0 14 9 M12.5 14 L12 18 L14 17 L16 18 L15.5 14"
    static let emptyHome = "M20 70 H100 M28 70 V34 H92 V70 M24 34 L30 20 H90 L96 34 Z M36 20 V34 M48 20 V34 M60 20 V34 M72 20 V34 M84 20 V34 M52 70 V48 H68 V70 M36 44 H46 V56 H36 Z M74 44 H84 V56 H74 Z"
    static let emptyInbox = "M18 20 H102 V66 H18 Z M18 20 L60 46 L102 20 M48 58 L55 64 L70 50"
    static let emptyReports = "M30 12 H86 A4 4 0 0 1 90 16 V64 H34 A4 4 0 0 1 30 60 Z M30 60 A4 4 0 0 1 34 56 H90 M42 24 H78 M42 32 H70 M76 64 V76 L80 72 L84 76 V64"
    static let emptySeason = "M12 50 H92 M19 50 A5 5 0 1 0 29 50 A5 5 0 1 0 19 50 M43 50 A5 5 0 1 0 53 50 A5 5 0 1 0 43 50 M67 50 A5 5 0 1 0 77 50 A5 5 0 1 0 67 50 M104 50 V22 M104 22 H116 L112 28 L116 34 H104"
    static let emptyCabinet = "M14 70 V30 A12 12 0 0 1 38 30 V70 Z M48 70 V30 A12 12 0 0 1 72 30 V70 Z M82 70 V30 A12 12 0 0 1 106 30 V70 Z M10 74 H110"
    static let emptyEquipment = "M18 68 L40 46 M35 41 A10 10 0 1 1 45 51 M62 38 H102 V70 H62 Z M62 38 L70 30 H110 L102 38 M102 70 L110 62 V30"
    static let emptyShowroom = "M16 58 V48 L30 46 L40 34 H78 L92 46 L104 48 V58 Z M28 58 A7 7 0 1 0 42 58 M78 58 A7 7 0 1 0 92 58 M58 34 V46 M10 72 H110"
    static let emptyYard = "M10 70 H110 M20 70 V30 M46 70 V30 M72 70 V30 M98 70 V30 M10 30 H110 M30 50 H36 M56 50 H62 M82 50 H88"
    static let emptyPens = "M20 46 A40 14 0 1 0 100 46 A40 14 0 1 0 20 46 M34 46 A26 8 0 1 0 86 46 A26 8 0 1 0 34 46 M46 20 C50 16 54 16 58 20 C62 24 66 24 70 20 C74 16 78 16 82 20"
    static let emptyCompanyGone = "M22 70 V26 H98 V70 M18 26 H102 M28 34 H92 M28 42 H92 M28 50 H92 M28 58 H92 M28 66 H92 M10 70 H110"
    static let emptyProducts = "M28 18 H64 L92 46 L64 74 H28 Z M40 32 A4 4 0 1 0 48 32 A4 4 0 1 0 40 32 M40 54 H70"
    static let emptyCustomers = "M14 62 H106 M20 62 V72 M100 62 V72 M46 62 A14 14 0 0 1 74 62 M60 48 V42 M55 42 H65"
    static let emptyGroup = "M50 70 V26 H70 V70 M56 34 H64 M56 44 H64 M56 54 H64 M18 70 V40 H38 V70 M82 70 V40 H102 V70 M10 70 H110"
    static let emptyBoardroom = "M30 30 H90 A10 10 0 0 1 100 40 V44 A10 10 0 0 1 90 54 H30 A10 10 0 0 1 20 44 V40 A10 10 0 0 1 30 30 Z M54 12 H66 V22 H54 Z M54 62 H66 V72 H54 Z"
    static let emptyNetwork = "M54 40 A6 6 0 1 0 66 40 A6 6 0 1 0 54 40 M66 40 H82 M88 40 H94 M100 40 H106 M56 35 L46 23 M42 18 L38 13 M56 45 L46 57 M42 62 L38 67"
    static let emptyFranchise = "M14 70 V40 H48 V70 M10 40 L18 30 H44 L52 40 M72 70 V40 H106 V70 M68 40 L76 30 H102 L110 40 M55 54 H65 M61 50 L65 54 L61 58"
    static let emptySupply = "M30 34 H70 V64 H30 Z M30 44 H70 M24 70 H76 M28 64 V70 M50 64 V70 M72 64 V70 M80 49 H104 M98 43 L104 49 L98 55"
    static let emptyStartups = "M24 26 H96 V72 H24 Z M60 14 L44 58 M60 14 L76 58 M52 38 H68 M57 11 A3 3 0 1 0 63 11 A3 3 0 1 0 57 11"
    static let emptyShares = "M26 16 H84 L94 26 V66 H26 Z M84 16 V26 H94 M38 32 H82 M38 40 H74 M60 56 A6 6 0 1 0 72 56 A6 6 0 1 0 60 56"
    static let emptyPartners = "M26 32 A10 10 0 1 0 46 32 A10 10 0 1 0 26 32 M18 62 C18 50 54 50 54 62 M74 32 A10 10 0 1 0 94 32 A10 10 0 1 0 74 32 M66 62 C66 50 102 50 102 62"
    static let emptyStatements = "M28 10 H92 V70 H28 Z M28 22 H92 M40 10 V70 M46 32 H84 M46 40 H84 M46 48 H84 M62 58 H84 V66 H62 Z"
    static let emptyLoans = "M40 40 A20 20 0 1 0 80 40 A20 20 0 1 0 40 40 M50 40 L57 47 L71 33"
    static let emptyActivity = "M14 62 H106 M14 18 V62 M24 50 H38 M44 50 H58 M64 50 H78 M84 50 H98"
    static let emptyDesk = "M12 46 H108 M20 46 V72 M100 46 V72 M70 46 V40 H90 V46 M80 40 L74 22 L88 14 M86 14 L96 22 M40 40 H60 V46 H40 Z"
    static let emptyNews = "M24 16 H96 V68 H24 Z M24 16 L20 20 V64 L24 68 M34 26 H86 M34 34 H58 M34 42 H58 M34 50 H58 M66 34 H86 V54 H66 Z"
    static let emptyReviews = "M22 18 H98 V54 H52 L38 66 V54 H22 Z M44 36 A3 3 0 1 0 50 36 A3 3 0 1 0 44 36 M57 36 A3 3 0 1 0 63 36 A3 3 0 1 0 57 36 M70 36 A3 3 0 1 0 76 36 A3 3 0 1 0 70 36"
    static let emptyRentals = "M24 40 A12 12 0 1 0 48 40 A12 12 0 1 0 24 40 M48 40 H96 M86 40 V50 M76 40 V48"
    static let emptyBasket = "M18 36 H102 L94 68 H26 Z M36 36 L50 14 M84 36 L70 14 M40 46 V58 M60 46 V58 M80 46 V58"
    static let emptyPolicies = "M60 10 L86 18 V38 C86 54 76 66 60 72 C44 66 34 54 34 38 V18 Z M60 28 V52 M48 40 H72"
    static let emptyVault = "M24 14 H96 V70 H24 Z M44 42 A16 16 0 1 0 76 42 A16 16 0 1 0 44 42 M60 26 V32 M60 52 V58 M44 42 H50 M70 42 H76"
    static let emptyMarketplace = "M16 30 H104 L98 18 H22 Z M22 30 V70 M98 30 V70 M22 50 H98 M40 50 V70 M80 50 V70"
    static let emptyAuctions = "M30 70 H70 M38 70 V62 H62 V70 M46 46 L72 20 L84 32 L58 58 Z M78 26 L98 46"
    static let emptyPortfolio = "M56 16 A24 24 0 1 0 80 40 H56 Z M64 10 A24 24 0 0 1 88 34 H64 Z"
    static let emptyExchange = "M20 16 H56 V68 H20 Z M64 16 H100 V68 H64 Z M28 28 H48 M28 38 H44 M72 28 H92 M72 38 H88"
    static let emptyFriends = "M30 30 A10 10 0 1 0 50 30 A10 10 0 1 0 30 30 M22 62 C22 48 58 48 58 62 M78 36 V52 M70 44 H86"
    static let accounting = "M5 4 H19 V20 H5 Z M8 8 H16 M8 12 H16 M8 16 H12"
    static let adminKey = "M12 3 L19 6 V11 C19 15.5 16 19 12 21 C8 19 5 15.5 5 11 V6 Z M12 9 V13 M12 16 V16.5"
    static let airStay = "M3 11 L12 4 L21 11 M5.5 9.5 V20 H18.5 V9.5 M9.5 20 V14 H14.5 V20"
    static let arrowIn = "M17 7 L7 17 M7 9 V17 H15"
    static let atlas = "M12 3 L19 6 V12 C19 16 16 19 12 21 C8 19 5 16 5 12 V6 Z M12 8.5 A3.5 3.5 0 1 0 12 15.5 A3.5 3.5 0 1 0 12 8.5 M8.5 12 H15.5"
    static let auctionGavel = "M10 4 L16 10 L13 13 L7 7 Z M11 12 L4 19 M13 20 H21"
    static let civicDome = "M4 20 H20 M6 20 V11 M10 20 V11 M14 20 V11 M18 20 V11 M3 11 H21 L12 4 Z"
    static let clock = "M12 4 A8 8 0 1 0 12 20 A8 8 0 1 0 12 4 M12 8 V12 L15 14"
    static let deskNotebook = "M6 4 H17 V20 H6 Z M9 4 V20 M12 8 H15 M12 11 H15"
    static let exit = "M10 4 H5 V20 H10 M9 12 H20 M16 8 L20 12 L16 16"
    static let marketplace = "M4 12 L12 4 H20 V12 L12 20 Z M16 8 A1 1 0 1 0 16 8.01"
    static let opsBox = "M4 8 L12 4 L20 8 V17 L12 21 L4 17 Z M4 8 L12 12 L20 8 M12 12 V21"
    static let opsWrench = "M14 4 L20 10 L17 13 L11 7 Z M12 9 L4 18 L6 20 L15 12"
    static let ovCalendar = "M5 5 H19 V20 H5 Z M5 10 H19 M9 3 V7 M15 3 V7"
    static let ovCoin = "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M9 12 H15 M9 9 H15"
    static let ovShield = "M12 3 L19 6 V12 C19 16 16 19 12 21 C8 19 5 16 5 12 V6 Z"
    static let people = "M3 20 C3 15 15 15 15 20 M15 15 C19 14.5 21.5 16.5 21.5 20 M9 5 A3 3 0 1 0 9 11 A3 3 0 1 0 9 5"
    static let rankPodium = "M3 20 H21 M4 20 V13 H9 V20 M9 20 V7 H15 V20 M15 20 V15 H20 V20"
    static let ring = "M12 4 A8 8 0 1 0 12 20 A8 8 0 1 0 12 4"
    static let rivalsFlag = "M7 4 V20 M7 5 H18 L15 8.5 L18 12 H7"
    static let save = "M5 4 H16 L19 7 V20 H5 Z M8 4 V9 H15 V4 M8 20 V14 H16 V20"
    static let search = "M11 4 A7 7 0 1 0 11 18 A7 7 0 1 0 11 4 M16 16 L20 20"
    static let suppliers = "M3 7 H14 V17 H3 Z M14 10 H18 L21 13 V17 H14 M7 19 A1.5 1.5 0 1 0 7 22 M17 19 A1.5 1.5 0 1 0 17 22"
    static let techPro = "M5 8 H19 L18 21 H6 Z M9 8 V6.5 A3 3 0 0 1 15 6.5 V8 M9.5 13 H14.5"
    static let edit = "M15 5 L19 9 L8 20 L4 20 L4 16 Z M13 7 L17 11"
    static let home = "M4 11 L12 4 L20 11 V20 H4 Z M10 20 V14 H14 V20"
    static let team = "M3 20 C3 15 15 15 15 20 M15 15 C19 14.5 21.5 16.5 21.5 20 M9 5 A3 3 0 1 0 9 11 A3 3 0 1 0 9 5"
    static let group = "M12 3 L21 8 L12 13 L3 8 Z M3 12 L12 17 L21 12 M3 16 L12 21 L21 16"
    static let projects = "M14 4 L20 10 L17 13 L11 7 Z M12 9 L4 18 L6 20 L15 12"
    static let phone = "M9.5 2.5 H14.5 A2.5 2.5 0 0 1 17 5 V19 A2.5 2.5 0 0 1 14.5 21.5 H9.5 A2.5 2.5 0 0 1 7 19 V5 A2.5 2.5 0 0 1 9.5 2.5 M10.5 18.5 H13.5"
    static let bank = "M3 10 L12 4 L21 10 M5 10 V18 M9 10 V18 M15 10 V18 M19 10 V18 M3 20 H21"
    static let inbox = "M3 13 L6 5 H18 L21 13 V19 H3 Z M3 13 H9 L10.5 15 H13.5 L15 13 H21"
    static let news = "M4 5 H17 V19 H6 C5 19 4 18 4 17 Z M17 8 H20 V17 C20 18 19 19 18 19 M7 9 H14 M7 12 H14 M7 15 H11"
    static let stats = "M5 20 V12 M10 20 V6 M15 20 V10 M20 20 V4"
    static let goals = "M12 3 V21 M12 4 H19 L16 8 L19 12 H12"
    static let world = "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M3 12 H21 M12 3 C8 8 8 16 12 21 M12 3 C16 8 16 16 12 21"
    static let luxury = "M12 4 L19 10 L12 20 L5 10 Z M5 10 H19"
    static let ventures = "M12 3 C16 6 17 11 14 16 L12 20 L10 16 C7 11 8 6 12 3 M9 17 L6 20 M15 17 L18 20"
    static let richList = "M4 18 L6 8 L10 12 L12 6 L14 12 L18 8 L20 18 Z"
    static let reports = "M6 3 H15 L19 7 V21 H6 Z M9 13 H16 M9 17 H16"
    static let achievements = "M8 4 H16 V10 C16 13 14 14 12 14 C10 14 8 13 8 10 Z M12 14 V18 M9 20 H15"
    static let settings = "M12 8 A4 4 0 1 0 12 16 A4 4 0 1 0 12 8 M12 2 V5 M12 19 V22 M2 12 H5 M19 12 H22"
    static let hire = "M12 5 V19 M5 12 H19"
    static let market = "M4 18 L9 12 L13 15 L20 6"
    static let invest = "M4 18 L9 12 L13 15 L20 6 M15 6 H20 V11"
    static let person = "M12 4.5 A3.5 3.5 0 1 0 12 11.5 A3.5 3.5 0 1 0 12 4.5 M5 20 C5 14 19 14 19 20"
    static let warning = "M12 3 L22 20 H2 Z M12 10 V14 M12 16.5 V17"
    static let back = "M15 5 L8 12 L15 19"
    static let chevron = "M9 5 L16 12 L9 19"
    static let gym = "M4 10 H20 M7 7 V13 M17 7 V13 M2 10 H4 M20 10 H22 M9 10 V17 M15 10 V17"
    static let cafe = "M5 9 H17 V15 C17 18 15 19 12 19 H10 C7 19 5 18 5 15 Z M17 10 H19 C21 10 21 14 18 14"
    static let ovKey = "M8 14 A4 4 0 1 0 8 6 A4 4 0 1 0 8 14 M11 10 H21 M17 10 V14"
    static let chevronDown = "M5 9 L12 16 L19 9"
    static let chevronUp = "M5 15 L12 8 L19 15"
    static let arrowOut = "M7 17 L17 7 M9 7 H17 V15"
    static let check = "M5 12 L10 17 L19 7"
    static let close = "M6 6 L18 18 M18 6 L6 18"
    static let minus = "M5 12 H19"
    static let sun = "M12 8 A4 4 0 1 0 12 16 A4 4 0 1 0 12 8 M12 2 V5 M12 19 V22 M2 12 H5 M19 12 H22"
    static let cloud = "M6 17 H17 C20 17 20 12 17 12 C17 8 11 7 9.5 11 C6 11 5 17 6 17 Z"
    static let rain = "M6 15 H17 C20 15 20 10 17 10 C17 6 11 5 9.5 9 C6 9 5 15 6 15 Z M9 18 L8 21 M13 18 L12 21 M17 18 L16 21"
    static let snow = "M12 3 V21 M4 7.5 L20 16.5 M4 16.5 L20 7.5"
    static let storm = "M13 3 L6 14 H12 L11 21 L18 10 H12 Z"
    static let share = "M12 15 V4 M8 8 L12 4 L16 8 M5 12 V20 H19 V12"
    static let download = "M12 4 V15 M8 11 L12 15 L16 11 M5 20 H19"
    static let info = "M12 4 A8 8 0 1 0 12 20 A8 8 0 1 0 12 4 M12 11 V16 M12 8 V8.5"
    static let calendar = "M4 6 H20 V20 H4 Z M4 10 H20 M8 3 V7 M16 3 V7"
    static let list = "M5 7 H19 M5 12 H19 M5 17 H19"
    static let lock = "M6 11 H18 V20 H6 Z M8 11 V8 A4 4 0 0 1 16 8 V11"
    static let sort = "M7 5 V19 M4 8 L7 5 L10 8 M17 19 V5 M14 16 L17 19 L20 16"
    static let cost = "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M9 12 H15 M9 9 H15 M9 15 H15"
    static let capacity = "M4 18 A8 8 0 0 1 20 18 M12 18 L16 11"
    static let building = "M5 21 V4 H15 V21 M15 9 H19 V21 M3 21 H21 M8 8 H12 M8 12 H12 M8 16 H12"
    static let opsPrice = "M3 12 L12 3 H20 V11 L11 20 Z M16 8 V8.5"
    static let opsRoute = "M3 7 H14 V17 H3 Z M14 10 H18 L21 13 V17 H14"
    static let opsMega = "M4 10 V14 H8 L15 18 V6 L8 10 Z M18 9 C19.5 10.5 19.5 13.5 18 15"
    static let opsPin = "M12 21 C7 15 5 12 5 9 A7 7 0 0 1 19 9 C19 12 17 15 12 21 M12 7 A2 2 0 1 0 12 11 A2 2 0 1 0 12 7"
    static let opsShield = "M12 3 L19 6 V12 C19 16 16 19 12 21 C8 19 5 16 5 12 V6 Z"
    static let shopBag = "M5 8 H19 L18 20 H6 Z M9 8 V6 A3 3 0 0 1 15 6 V8 M9 12 V13 M15 12 V13"
    static let coinStack = "M12 4 A8 8 0 1 0 12 20 A8 8 0 1 0 12 4 M12 7.5 V16.5 M9.5 10 H13.5 M10.5 14 H14.5"
    static let watchEye = "M2 12 C6 6 18 6 22 12 C18 18 6 18 2 12 M12 9 A3 3 0 1 0 12 15 A3 3 0 1 0 12 9"
}

struct MBGlyphShape: Shape {
    let icon: MBIcon

    func path(in rect: CGRect) -> Path {
        let box = icon.viewBox
        let s = min(rect.width / box.width, rect.height / box.height)
        let dx = rect.minX + (rect.width - box.width * s) / 2
        let dy = rect.minY + (rect.height - box.height * s) / 2
        return SVGPathData.cached(icon.glyph ?? "").applying(CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: dx, ty: dy))
    }
}

struct MBSVGShape: Shape {
    var svg: String

    func path(in rect: CGRect) -> Path {
        let side: CGFloat = min(rect.width, rect.height)
        let scale: CGFloat = side / 24
        let dx: CGFloat = rect.minX + (rect.width - side) / 2
        let dy: CGFloat = rect.minY + (rect.height - side) / 2
        return SVGPathData.cached(svg).applying(CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(translationX: dx, y: dy)))
    }
}

struct MBGlyphView: View {
    var glyph: String
    var size: CGFloat = MB.Icon.m
    var tint: Color? = nil

    var body: some View {
        let ink: Color = tint ?? MB.brass
        if let icon = MBIcon(path: glyph) {
            MBIconView(icon, size: size, color: ink)
        } else {
            MBSVGShape(svg: glyph)
                .stroke(ink, style: StrokeStyle(lineWidth: size / 24 * MB.Stroke.icon, lineCap: .round, lineJoin: .round))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

enum SVGPathData {
    private static let lock = NSLock()
    private static var parsed: [String: Path] = [:]

    static func cached(_ d: String) -> Path {
        lock.lock()
        let hit: Path? = parsed[d]
        lock.unlock()
        if let hit { return hit }
        let p: Path = parse(d)
        lock.lock()
        parsed[d] = p
        lock.unlock()
        return p
    }

    static func parse(_ d: String) -> Path {
        let toks: [String] = tokens(d)
        var path = Path()
        var i = 0
        var cmd = ""
        var cur = CGPoint.zero
        var start = CGPoint.zero

        func num() -> CGFloat {
            guard i < toks.count else { return 0 }
            let v = Double(toks[i]) ?? 0
            i += 1
            return CGFloat(v)
        }

        while i < toks.count {
            if let f = toks[i].first, f.isLetter {
                cmd = toks[i]
                i += 1
                if cmd == "Z" || cmd == "z" {
                    path.closeSubpath()
                    cur = start
                    continue
                }
            }
            switch cmd {
            case "M", "m":
                let x = num(), y = num()
                let p = cmd == "M" ? CGPoint(x: x, y: y) : CGPoint(x: cur.x + x, y: cur.y + y)
                path.move(to: p); cur = p; start = p
                cmd = cmd == "M" ? "L" : "l"
            case "L", "l":
                let x = num(), y = num()
                let p = cmd == "L" ? CGPoint(x: x, y: y) : CGPoint(x: cur.x + x, y: cur.y + y)
                path.addLine(to: p); cur = p
            case "H", "h":
                let x = num()
                let p = CGPoint(x: cmd == "H" ? x : cur.x + x, y: cur.y)
                path.addLine(to: p); cur = p
            case "V", "v":
                let y = num()
                let p = CGPoint(x: cur.x, y: cmd == "V" ? y : cur.y + y)
                path.addLine(to: p); cur = p
            case "C", "c":
                let rel = cmd == "c"
                let ox: CGFloat = rel ? cur.x : 0
                let oy: CGFloat = rel ? cur.y : 0
                let x1 = num(), y1 = num(), x2 = num(), y2 = num(), x = num(), y = num()
                let c1 = CGPoint(x: ox + x1, y: oy + y1)
                let c2 = CGPoint(x: ox + x2, y: oy + y2)
                let p = CGPoint(x: ox + x, y: oy + y)
                path.addCurve(to: p, control1: c1, control2: c2); cur = p
            case "A", "a":
                let rel = cmd == "a"
                let rx = num(), ry = num()
                _ = num()
                let large = num() != 0
                let sweep = num() != 0
                let x = num(), y = num()
                let p = CGPoint(x: rel ? cur.x + x : x, y: rel ? cur.y + y : y)
                addArc(&path, from: cur, rx: rx, ry: ry, large: large, sweep: sweep, to: p)
                cur = p
            default:
                i += 1
            }
        }
        return path
    }

    private static func tokens(_ d: String) -> [String] {
        var out: [String] = []
        var cur = ""
        for ch in d {
            if ch.isLetter {
                if !cur.isEmpty { out.append(cur); cur = "" }
                out.append(String(ch))
            } else if ch == " " || ch == "," {
                if !cur.isEmpty { out.append(cur); cur = "" }
            } else if ch == "-" {
                if !cur.isEmpty { out.append(cur) }
                cur = "-"
            } else {
                cur.append(ch)
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    private static func addArc(_ path: inout Path, from p0: CGPoint, rx rx0: CGFloat, ry ry0: CGFloat, large: Bool, sweep: Bool, to p1: CGPoint) {
        if p0 == p1 { return }
        var rx: Double = Double(abs(rx0)), ry: Double = Double(abs(ry0))
        if rx == 0 || ry == 0 { path.addLine(to: p1); return }
        let x0 = Double(p0.x), y0 = Double(p0.y), x1 = Double(p1.x), y1 = Double(p1.y)
        let dx2: Double = (x0 - x1) / 2
        let dy2: Double = (y0 - y1) / 2
        let lambda: Double = (dx2 * dx2) / (rx * rx) + (dy2 * dy2) / (ry * ry)
        if lambda > 1 { let s = lambda.squareRoot(); rx *= s; ry *= s }
        let rx2: Double = rx * rx, ry2: Double = ry * ry
        let num: Double = rx2 * ry2 - rx2 * dy2 * dy2 - ry2 * dx2 * dx2
        let den: Double = rx2 * dy2 * dy2 + ry2 * dx2 * dx2
        let sign: Double = large == sweep ? -1 : 1
        let coef: Double = den == 0 ? 0 : sign * max(0, num / den).squareRoot()
        let cxp: Double = coef * rx * dy2 / ry
        let cyp: Double = -coef * ry * dx2 / rx
        let cx: Double = cxp + (x0 + x1) / 2
        let cy: Double = cyp + (y0 + y1) / 2
        let theta1: Double = atan2((dy2 - cyp) / ry, (dx2 - cxp) / rx)
        let theta2: Double = atan2((-dy2 - cyp) / ry, (-dx2 - cxp) / rx)
        var delta: Double = theta2 - theta1
        if !sweep && delta > 0 { delta -= 2 * Double.pi }
        if sweep && delta < 0 { delta += 2 * Double.pi }
        let n: Int = min(8, max(1, Int(saturating: (abs(delta) / (Double.pi / 2)).rounded(.up))))
        let step: Double = delta / Double(n)
        let k: Double = 4.0 / 3.0 * tan(step / 4)
        for j in 0..<n {
            let a1: Double = theta1 + Double(j) * step
            let a2: Double = a1 + step
            let c1 = CGPoint(x: cx + rx * (cos(a1) - k * sin(a1)), y: cy + ry * (sin(a1) + k * cos(a1)))
            let c2 = CGPoint(x: cx + rx * (cos(a2) + k * sin(a2)), y: cy + ry * (sin(a2) - k * cos(a2)))
            let end = CGPoint(x: cx + rx * cos(a2), y: cy + ry * sin(a2))
            path.addCurve(to: end, control1: c1, control2: c2)
        }
    }
}
