#!/bin/bash


# Check and install ImageMagick, pngquant, and WebP if missing
MISSING_PKGS=()
command -v convert &>/dev/null || MISSING_PKGS+=("imagemagick")
command -v pngquant &>/dev/null || MISSING_PKGS+=("pngquant")
command -v cwebp &>/dev/null || MISSING_PKGS+=("webp")

if [ ${#MISSING_PKGS[@]} -gt 0 ]; then
    echo "Installing missing dependencies: ${MISSING_PKGS[*]}"
    sudo apt update && sudo apt install -y "${MISSING_PKGS[@]}"
else
    echo "All dependencies (ImageMagick, pngquant, webp) are already installed."
fi


BLOG_DIR="content/blog"
# Maximum allowed size for a sharing image in Kilobytes
SIZE_THRESHOLD_KB=500
# Convert threshold to bytes for precise mathematical comparison
SIZE_THRESHOLD_BYTES=$((SIZE_THRESHOLD_KB * 1024))


if [ ! -d "$BLOG_DIR" ]; then
    echo "Error: Directory $BLOG_DIR not found. Run this from your project root."
    exit 1
fi

echo "Starting universal image optimization and document rerouting..."
echo "--------------------------------------------------------"

# Loop through all files ending with "featured" followed by a common image extension
# Match any case-insensitive combo containing featured surrounded by - or _
find "$BLOG_DIR" -type f \( \
    -iname "*featured*.png" -o -iname "*featured*.jpg" -o \
    -iname "*featured*.jpeg" -o -iname "*featured*.webp" \
\) | while read -r img_path; do

    dir_name=$(dirname "$img_path")
    base_name=$(basename "$img_path")
    ext="${base_name##*.}"
    ext_lower=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
    # Isolate the name without extension
    name_no_ext="${base_name%.*}"
    
    # Determine the uncompressed backup name based on your naming convention
    # Handle stripping featured with either hyphens or underscores
    if [[ "$name_no_ext" =~ ^[fF][eE][aA][tT][uU][rR][eE][dD]$ ]]; then
        backup_name="old-uncompressed-banner.${ext_lower}"
    elif [[ "$name_no_ext" =~ ^[fF][eE][aA][tT][uU][rR][eE][dD][-_] ]]; then
        # Matches featured-name or featured_name -> strip "featured" from the front
        backup_name="${name_no_ext#*[fF][eE][aA][tT][uU][rR][eE][dD][-_]}.${ext_lower}"
    elif [[ "$name_no_ext" =~ [-_][fF][eE][aA][tT][uU][rR][eE][dD]$ ]]; then
        # Matches name-featured or name_featured -> strip "featured" from the back
        backup_name="${name_no_ext%[-_][fF][eE][aA][tT][uU][rR][eE][dD]}.${ext_lower}"
    else
        # Catch-all fallback just in case "featured" is buried inside the name string
        backup_name=$(echo "$name_no_ext" | sed -E 's/[-_]?featured[-_]?//Ig')
        backup_name="${backup_name}.${ext_lower}"
    fi
    
    backup_path="${dir_name}/${backup_name}"
    
    
    # Get the file size of the current featured image in bytes
    current_size_bytes=$(stat -c%s "$img_path")
    current_size_kb=$((current_size_bytes / 1024))
    # Check if the file is already under our threshold
    if [ "$current_size_bytes" -le "$SIZE_THRESHOLD_BYTES" ]; then
        echo "Skipping: $dir_name $base_name ($current_size_kb KB is already under ${SIZE_THRESHOLD_KB} KB limit)"
        continue
    fi
    # only process if image above threshold size
    echo "Processing large file: $img_path ($current_size_kb KB)"

    
    # 1. Copy the original uncompressed file to its new name
    cp "$img_path" "$backup_path"
    echo "   -> Copied original to: $backup_name"
    
    # 2. Compress the backup to recreate the target 'featured' filename
    # Custom optimization paths per file type
    case "$ext_lower" in
        png)
            if pngquant --quality=65-80 --speed 1 "$backup_path" --output "${img_path}.tmp" 2>/dev/null; then
                convert "${img_path}.tmp" -strip "$img_path"
                rm "${img_path}.tmp"
            else
                convert "$backup_path" -strip -define png:compression-level=9 "$img_path"
            fi
            ;;
        jpg|jpeg)
            # -strip removes profile data, -interlace Plane enables progressive compression
            # -sampling-factor 4:2:0 aggressively downsamples chroma channels (huge savings)
            convert "$backup_path" -strip -sampling-factor 4:2:0 -interlace Plane -quality 75 "$img_path"
            ;;
        webp)
            # cwebp provides high-fidelity, tight webp encoding
            if command -v cwebp &>/dev/null; then
                cwebp -q 75 "$backup_path" -o "$img_path" &>/dev/null
            else
                convert "$backup_path" -strip -quality 75 "$img_path"
            fi
            ;;
    esac
    
    # Check if compression alone failed to drop it under the threshold
    # If so, resize and drop quality further
    new_bytes=$(stat -c%s "$img_path")
    if [ "$new_bytes" -gt "$SIZE_THRESHOLD_BYTES" ]; then
        echo "   -> [Warning] Quality drop alone wasn't enough ($((new_bytes/1024)) KB). Enforcing physical downscaling fallback..."
        
        case "$ext_lower" in
            png)
                # 1. Force palette reduction to 256 colors
                if pngquant --colors 256 --quality=40-60 --speed 1 --force "$backup_path" --output "${img_path}.tmp" 2>/dev/null; then
                    # CRITICAL FIX: Move the file directly instead of running 'convert' on it, 
                    # which was stripping pngquant's compression and inflating the file size.
                    mv "${img_path}.tmp" "$img_path"
                else
                    # Fallback if pngquant fails completely
                    convert "$backup_path" -strip -define png:compression-level=9 "$img_path"
                fi

                # 2. SIZE CHECK: If it is STILL too large, force-convert the payload into a JPEG 
                # while keeping your original extension so your front matter doesn't break.
                png_check_bytes=$(stat -c%s "$img_path")
                if [ "$png_check_bytes" -gt "$SIZE_THRESHOLD_BYTES" ]; then
                    echo "   -> [Critical] 256-color PNG is still $((png_check_bytes/1024)) KB. Converting internal data structure to optimized JPEG..."
                    
                    # 'jpeg:' forces ImageMagick to write ultra-lean JPEG binary data, 
                    # even though it saves it into your required text filename (e.g., featured.png)
                    convert "$backup_path" -strip -sampling-factor 4:2:0 -interlace Plane -quality 70 jpeg:"$img_path"
                fi
                ;;
            jpg|jpeg)
                # Downscale to a web-safe maximum width of 1200px and drop quality to 65
                convert "$backup_path" -resize "1200x>" -strip -sampling-factor 4:2:0 -interlace Plane -quality 65 "$img_path"
                ;;
            webp)
                if command -v cwebp &>/dev/null; then
                    cwebp -q 60 -resize 1200 0 "$backup_path" -o "$img_path" &>/dev/null
                else
                    convert "$backup_path" -resize "1200x>" -strip -quality 60 "$img_path"
                fi
                ;;
        esac
        
        final_bytes=$(stat -c%s "$img_path")
        echo "   -> [Fallback Success] Force-scaled asset to downsized size: $((final_bytes/1024)) KB"
    fi
    
    old_size=$(du -kh "$backup_path" | cut -f1)
    new_size=$(du -kh "$img_path" | cut -f1)
    echo "   -> Compressed sharing asset created: $base_name ($old_size -> $new_size)"
    
    # 3. Find and update .Rmd or .qmd files to map to the uncompressed backup image
    find "$dir_name" -maxdepth 1 -type f \( -name "*.Rmd" -o -name "*.qmd" \) | while read -r doc_file; do
        # Replace occurrences of the old filename with the uncompressed backup filename
        if grep -q "$base_name" "$doc_file"; then
            sed -i "s/$base_name/$backup_name/g" "$doc_file"
            echo "   -> Updated image routing inside: $(basename "$doc_file")"
        fi
    done
    echo "--------------------------------------------------------"
done

echo "System complete! Shared images are lean, and markdown posts now render the uncompressed originals."