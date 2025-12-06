#!/usr/bin/env python3
"""
Convert HTML presentation to PowerPoint (PPTX) format.
"""

from bs4 import BeautifulSoup
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.enum.text import PP_ALIGN
from pptx.dml.color import RGBColor
import re

def clean_text(text):
    """Remove extra whitespace and clean text."""
    if not text:
        return ""
    # Remove extra whitespace
    text = re.sub(r'\s+', ' ', text)
    # Remove HTML entities
    text = text.replace('&nbsp;', ' ')
    return text.strip()

def extract_text_from_element(element):
    """Extract all text from an HTML element, preserving structure."""
    if element is None:
        return ""
    
    # Get direct text
    text = element.get_text(separator=' ', strip=True)
    return clean_text(text)

def create_pptx_from_html(html_file, output_file):
    """Convert HTML presentation to PPTX."""
    
    # Read HTML file as binary and parse
    with open(html_file, 'rb') as f:
        html_bytes = f.read()
    
    # Parse HTML (BeautifulSoup handles encoding automatically)
    soup = BeautifulSoup(html_bytes, 'html.parser')
    
    # Create PowerPoint presentation
    prs = Presentation()
    prs.slide_width = Inches(10)
    prs.slide_height = Inches(7.5)
    
    # Find all slides
    slides = soup.find_all('div', class_='slide')
    if not slides:
        # Try alternative search
        slides = soup.find_all('div', attrs={'class': lambda x: x and 'slide' in ' '.join(x) if isinstance(x, list) else 'slide' in str(x)})
    
    print(f"Found {len(slides)} slides in HTML")
    
    for slide_html in slides:
        # Create a blank slide layout
        slide_layout = prs.slide_layouts[6]  # Blank layout
        slide = prs.slides.add_slide(slide_layout)
        
        # Extract slide content
        content = []
        
        # Extract h1 (title)
        h1 = slide_html.find('h1')
        if h1:
            title_text = extract_text_from_element(h1)
            if title_text:
                content.append(('title', title_text))
        
        # Extract h2 (section headers)
        h2s = slide_html.find_all('h2')
        for h2 in h2s:
            text = extract_text_from_element(h2)
            if text:
                content.append(('h2', text))
        
        # Extract subtitle
        subtitle = slide_html.find('p', class_='subtitle')
        if subtitle:
            text = extract_text_from_element(subtitle)
            if text:
                content.append(('subtitle', text))
        
        # Extract paragraphs
        paragraphs = slide_html.find_all('p')
        for p in paragraphs:
            if 'subtitle' not in p.get('class', []):
                text = extract_text_from_element(p)
                if text and text not in [c[1] for c in content]:
                    content.append(('paragraph', text))
        
        # Extract lists
        lists = slide_html.find_all(['ul', 'ol'])
        for ul in lists:
            items = []
            for li in ul.find_all('li'):
                item_text = extract_text_from_element(li)
                if item_text:
                    items.append(item_text)
            if items:
                content.append(('list', items))
        
        # Extract feature cards
        feature_cards = slide_html.find_all('div', class_='feature-card')
        for card in feature_cards:
            title = card.find('div', class_='feature-title')
            desc = card.find('div', class_='feature-desc')
            if title and desc:
                title_text = extract_text_from_element(title)
                desc_text = extract_text_from_element(desc)
                if title_text and desc_text:
                    content.append(('feature', (title_text, desc_text)))
        
        # Extract stat cards
        stat_cards = slide_html.find_all('div', class_='stat-card')
        stats = []
        for card in stat_cards:
            number = card.find('div', class_='stat-number')
            label = card.find('div', class_='stat-label')
            if number and label:
                num_text = extract_text_from_element(number)
                label_text = extract_text_from_element(label)
                if num_text and label_text:
                    stats.append((num_text, label_text))
        if stats:
            content.append(('stats', stats))
        
        # Extract device type cards
        device_cards = slide_html.find_all('div', class_='device-type-card')
        devices = []
        for card in device_cards:
            title = card.find('div', class_='device-type-title')
            sensors = card.find('div', class_='device-sensors')
            if title:
                title_text = extract_text_from_element(title)
                sensor_text = extract_text_from_element(sensors) if sensors else ""
                if title_text:
                    devices.append((title_text, sensor_text))
        if devices:
            content.append(('devices', devices))
        
        # Extract role cards
        role_cards = slide_html.find_all('div', class_='role-card')
        roles = []
        for card in role_cards:
            icon = card.find('div', class_='role-icon')
            title = card.find('div', class_='role-title')
            permissions = card.find('ul', class_='role-permissions')
            if title:
                title_text = extract_text_from_element(title)
                perm_items = []
                if permissions:
                    for li in permissions.find_all('li'):
                        perm_text = extract_text_from_element(li)
                        if perm_text:
                            perm_items.append(perm_text)
                roles.append((title_text, perm_items))
        if roles:
            content.append(('roles', roles))
        
        # Extract code snippets
        code_snippets = slide_html.find_all('div', class_='code-snippet')
        for code in code_snippets:
            code_text = extract_text_from_element(code)
            if code_text:
                content.append(('code', code_text))
        
        # Extract pre-formatted text (architecture diagrams)
        pre_blocks = slide_html.find_all('pre')
        for pre in pre_blocks:
            pre_text = extract_text_from_element(pre)
            if pre_text:
                content.append(('pre', pre_text))
        
        # Extract h3 headers
        h3s = slide_html.find_all('h3')
        for h3 in h3s:
            text = extract_text_from_element(h3)
            if text:
                content.append(('h3', text))
        
        # Extract sensor items
        sensor_items = slide_html.find_all('div', class_='sensor-item')
        sensors = []
        for item in sensor_items:
            text = extract_text_from_element(item)
            if text:
                sensors.append(text)
        if sensors:
            content.append(('sensors', sensors))
        
        # Extract tech badges
        tech_badges = slide_html.find_all('span', class_='tech-badge')
        techs = []
        for badge in tech_badges:
            text = extract_text_from_element(badge)
            if text:
                techs.append(text)
        if techs:
            content.append(('tech', techs))
        
        # Extract timeline items
        timeline_items = slide_html.find_all('div', class_='timeline-item')
        timeline = []
        for item in timeline_items:
            h3 = item.find('h3')
            p = item.find('p')
            if h3 and p:
                h3_text = extract_text_from_element(h3)
                p_text = extract_text_from_element(p)
                if h3_text and p_text:
                    timeline.append((h3_text, p_text))
        if timeline:
            content.append(('timeline', timeline))
        
        # Extract highlight box content
        highlight_boxes = slide_html.find_all('div', class_='highlight-box')
        for box in highlight_boxes:
            h3 = box.find('h3')
            p = box.find('p')
            ul = box.find('ul')
            if h3:
                h3_text = extract_text_from_element(h3)
                p_text = extract_text_from_element(p) if p else ""
                items = []
                if ul:
                    for li in ul.find_all('li'):
                        item_text = extract_text_from_element(li)
                        if item_text:
                            items.append(item_text)
                content.append(('highlight', (h3_text, p_text, items)))
        
        # Now add content to slide
        left = Inches(0.5)
        top = Inches(0.5)
        width = Inches(9)
        height = Inches(6.5)
        
        current_top = top
        
        for content_type, content_data in content:
            if content_type == 'title':
                # Add title
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(1))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                p = text_frame.paragraphs[0]
                p.text = content_data
                p.font.size = Pt(44)
                p.font.bold = True
                p.font.color.rgb = RGBColor(33, 150, 243)  # Primary blue
                p.alignment = PP_ALIGN.CENTER
                current_top += Inches(1.2)
            
            elif content_type == 'h2':
                # Add h2 header
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(0.6))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                p = text_frame.paragraphs[0]
                p.text = content_data
                p.font.size = Pt(32)
                p.font.bold = True
                p.font.color.rgb = RGBColor(25, 118, 210)  # Primary dark
                current_top += Inches(0.7)
            
            elif content_type == 'subtitle':
                # Add subtitle
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(0.5))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                p = text_frame.paragraphs[0]
                p.text = content_data
                p.font.size = Pt(18)
                p.font.color.rgb = RGBColor(102, 102, 102)  # Text light
                p.alignment = PP_ALIGN.CENTER
                current_top += Inches(0.6)
            
            elif content_type == 'h3':
                # Add h3 header
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(0.5))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                p = text_frame.paragraphs[0]
                p.text = content_data
                p.font.size = Pt(24)
                p.font.bold = True
                p.font.color.rgb = RGBColor(33, 33, 33)  # Dark
                current_top += Inches(0.6)
            
            elif content_type == 'paragraph':
                # Add paragraph
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(0.8))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                p = text_frame.paragraphs[0]
                p.text = content_data
                p.font.size = Pt(14)
                current_top += Inches(0.9)
            
            elif content_type == 'list':
                # Add bullet list
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(min(1.5, len(content_data) * 0.3)))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                for i, item in enumerate(content_data):
                    if i == 0:
                        p = text_frame.paragraphs[0]
                    else:
                        p = text_frame.add_paragraph()
                    p.text = f"• {item}"
                    p.font.size = Pt(12)
                    p.level = 0
                current_top += Inches(min(1.6, len(content_data) * 0.35))
            
            elif content_type == 'feature':
                # Add feature card
                title_text, desc_text = content_data
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(1))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                p = text_frame.paragraphs[0]
                p.text = f"{title_text}\n{desc_text}"
                p.font.size = Pt(12)
                p.font.bold = True
                p.runs[0].font.bold = True
                if len(p.runs) > 1:
                    p.runs[1].font.bold = False
                current_top += Inches(1.1)
            
            elif content_type == 'stats':
                # Add stats in a row
                stat_width = width / len(content_data)
                for i, (num, label) in enumerate(content_data):
                    stat_left = left + (i * stat_width)
                    textbox = slide.shapes.add_textbox(stat_left, current_top, stat_width - Inches(0.1), Inches(1.5))
                    text_frame = textbox.text_frame
                    text_frame.word_wrap = True
                    p = text_frame.paragraphs[0]
                    p.text = f"{num}\n{label}"
                    p.font.size = Pt(14)
                    p.font.bold = True
                    p.alignment = PP_ALIGN.CENTER
                current_top += Inches(1.6)
            
            elif content_type == 'devices':
                # Add device cards
                device_width = width / min(len(content_data), 3)
                rows = (len(content_data) + 2) // 3
                for i, (title, sensors) in enumerate(content_data):
                    row = i // 3
                    col = i % 3
                    device_left = left + (col * device_width)
                    device_top = current_top + (row * Inches(1.2))
                    textbox = slide.shapes.add_textbox(device_left, device_top, device_width - Inches(0.1), Inches(1))
                    text_frame = textbox.text_frame
                    text_frame.word_wrap = True
                    p = text_frame.paragraphs[0]
                    p.text = f"{title}\n{sensors}" if sensors else title
                    p.font.size = Pt(11)
                    p.font.bold = True
                    if sensors:
                        p.runs[0].font.bold = True
                        if len(p.runs) > 1:
                            p.runs[1].font.bold = False
                current_top += Inches(rows * 1.3)
            
            elif content_type == 'roles':
                # Add role cards
                role_width = width / min(len(content_data), 4)
                for i, (title, perms) in enumerate(content_data):
                    role_left = left + (i * role_width)
                    textbox = slide.shapes.add_textbox(role_left, current_top, role_width - Inches(0.1), Inches(2))
                    text_frame = textbox.text_frame
                    text_frame.word_wrap = True
                    p = text_frame.paragraphs[0]
                    p.text = title
                    p.font.size = Pt(14)
                    p.font.bold = True
                    for perm in perms:
                        p2 = text_frame.add_paragraph()
                        p2.text = f"• {perm}"
                        p2.font.size = Pt(10)
                        p2.level = 1
                current_top += Inches(2.2)
            
            elif content_type == 'code' or content_type == 'pre':
                # Add code/pre block
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(1.5))
                text_frame = textbox.text_frame
                text_frame.word_wrap = False
                p = text_frame.paragraphs[0]
                p.text = content_data
                p.font.size = Pt(10)
                p.font.name = 'Courier New'
                current_top += Inches(1.6)
            
            elif content_type == 'sensors':
                # Add sensor items in a grid
                sensor_width = width / min(len(content_data), 4)
                rows = (len(content_data) + 3) // 4
                for i, sensor in enumerate(content_data):
                    row = i // 4
                    col = i % 4
                    sensor_left = left + (col * sensor_width)
                    sensor_top = current_top + (row * Inches(0.5))
                    textbox = slide.shapes.add_textbox(sensor_left, sensor_top, sensor_width - Inches(0.1), Inches(0.4))
                    text_frame = textbox.text_frame
                    text_frame.word_wrap = True
                    p = text_frame.paragraphs[0]
                    p.text = sensor
                    p.font.size = Pt(10)
                    p.alignment = PP_ALIGN.CENTER
                current_top += Inches(rows * 0.6)
            
            elif content_type == 'tech':
                # Add tech badges
                tech_text = " • ".join(content_data)
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(0.5))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                p = text_frame.paragraphs[0]
                p.text = tech_text
                p.font.size = Pt(11)
                current_top += Inches(0.6)
            
            elif content_type == 'timeline':
                # Add timeline items
                for h3_text, p_text in content_data:
                    textbox = slide.shapes.add_textbox(left, current_top, width, Inches(0.8))
                    text_frame = textbox.text_frame
                    text_frame.word_wrap = True
                    p = text_frame.paragraphs[0]
                    p.text = f"{h3_text}\n{p_text}"
                    p.font.size = Pt(11)
                    p.font.bold = True
                    if len(p.runs) > 1:
                        p.runs[1].font.bold = False
                    current_top += Inches(0.9)
            
            elif content_type == 'highlight':
                # Add highlight box
                h3_text, p_text, items = content_data
                textbox = slide.shapes.add_textbox(left, current_top, width, Inches(min(2, 0.8 + len(items) * 0.3)))
                text_frame = textbox.text_frame
                text_frame.word_wrap = True
                p = text_frame.paragraphs[0]
                p.text = h3_text
                p.font.size = Pt(16)
                p.font.bold = True
                p.font.color.rgb = RGBColor(255, 255, 255)  # White
                if p_text:
                    p2 = text_frame.add_paragraph()
                    p2.text = p_text
                    p2.font.size = Pt(12)
                    p2.font.color.rgb = RGBColor(255, 255, 255)
                for item in items:
                    p3 = text_frame.add_paragraph()
                    p3.text = f"• {item}"
                    p3.font.size = Pt(11)
                    p3.font.color.rgb = RGBColor(255, 255, 255)
                    p3.level = 0
                # Set background color (approximate gradient)
                fill = textbox.fill
                fill.solid()
                fill.fore_color.rgb = RGBColor(102, 126, 234)  # Purple gradient
                current_top += Inches(min(2.1, 0.9 + len(items) * 0.35))
            
            # Check if we're running out of space
            if current_top > Inches(7):
                break
    
    # Save presentation
    prs.save(output_file)
    print(f"PowerPoint presentation saved to: {output_file}")
    print(f"Total slides: {len(slides)}")

if __name__ == "__main__":
    import sys
    import os
    
    html_file = "presentation.html"
    output_file = "presentation.pptx"
    
    if len(sys.argv) > 1:
        html_file = sys.argv[1]
    if len(sys.argv) > 2:
        output_file = sys.argv[2]
    
    if not os.path.exists(html_file):
        print(f"Error: HTML file '{html_file}' not found!")
        sys.exit(1)
    
    try:
        create_pptx_from_html(html_file, output_file)
    except Exception as e:
        print(f"Error creating PowerPoint: {e}")
        import traceback
        traceback.print_exc()
        sys.exit(1)

